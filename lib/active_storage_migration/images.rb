# One-time migration of Image files from Paperclip to Active Storage, see #5003.
#
# Copies (does not move) each Paperclip original into Active Storage, re-hashing it on the way.
# Re-runnable: images that already have an attachment are skipped.
#
# Validations are intentionally bypassed: legacy data includes duplicate files within a project,
# these must migrate as they are. Likewise the legacy content type is kept, not re-identified.
#
# Authored with assistance from Claude (Anthropic)
module ActiveStorageMigration
  class Images

    # detected_content_type: only when it differs from the (kept) legacy image_file_content_type
    MANIFEST_HEADERS = %w{image_id project_id status paperclip_path previous_fingerprint sha blob_id blob_key detected_content_type}.freeze

    REPORT_HEADERS = %w{short_key status image_id project_id old_url new_url}.freeze

    # /system/images/image_files/000/001/234/original/name.png
    PAPERCLIP_URL = %r{/system/images/image_files/(\d{3})/(\d{3})/(\d{3})/(original|medium|thumb)/}

    attr_reader :paperclip_root, :manifest_path, :dry_run

    # @param paperclip_root [Pathname, String] the Paperclip storage root, by default public/system
    # @param manifest_path [Pathname, String] CSV, one row per image processed; appended to
    # @param dry_run [Boolean] report only, change nothing
    def initialize(paperclip_root: Rails.root.join('public/system'), manifest_path:, dry_run: false)
      @paperclip_root = Pathname.new(paperclip_root)
      @manifest_path = Pathname.new(manifest_path)
      @dry_run = dry_run
    end

    # @return [Pathname] where Paperclip stored the original
    def paperclip_path(image)
      paperclip_root.join('images/image_files', id_partition(image.id), 'original', image.image_file_file_name.to_s)
    end

    # @param scope [ActiveRecord::Relation] images to consider
    # @return [Hash] counts by status
    def migrate_images(scope: Image.all)
      counts = Hash.new(0)

      with_csv(manifest_path, MANIFEST_HEADERS) do |manifest|
        scope.where.missing(:image_file_attachment).find_each do |image|
          row = migrate_image(image)
          counts[row['status']] += 1
          counts['detected_content_type_differs'] += 1 if row['detected_content_type']
          manifest << row.values_at(*MANIFEST_HEADERS)
        end
      end

      counts
    end

    # Points shortened urls for Paperclip files at the (token authorized) sha url of the same size.
    # The short key is unchanged, so published short links (e.g. in documentation) keep working.
    # Images that aren't migrated yet, or whose project has no API token (isn't public), are left alone.
    # Re-runnable: rewritten urls no longer match.
    # @param report_path [Pathname, String, nil] CSV, one row per short url considered; appended to
    # @param batch_size [Integer] short urls per batch (images and tokens are loaded per batch)
    # @return [Hash] counts by status
    def rewrite_shortened_urls(report_path: nil, batch_size: 1000)
      counts = Hash.new(0)

      with_csv(report_path, REPORT_HEADERS) do |report|
        Shortener::ShortenedUrl.where('url LIKE ?', '%/system/images/image_files/%').in_batches(of: batch_size) do |batch|
          shorts = batch.to_a
          images = Image.where(id: shorts.filter_map { |s| paperclip_image_id(s.url) }).with_attached_image_file.index_by(&:id)
          tokens = Project.where(id: images.values.map(&:project_id).uniq).pluck(:id, :api_access_token).to_h

          shorts.each do |short|
            row = rewrite_short_url(short, images, tokens)
            counts[row['status']] += 1
            report << row.values_at(*REPORT_HEADERS) if report
          end
        end
      end

      counts
    end

    private

    # @return [Hash] a manifest row
    def migrate_image(image)
      path = paperclip_path(image)
      row = {
        'image_id' => image.id,
        'project_id' => image.project_id,
        'paperclip_path' => path.to_s,
        'previous_fingerprint' => image.image_file_fingerprint
      }

      if !File.exist?(path)
        return row.merge('status' => 'missing_file')
      end

      sha = Digest::MD5.file(path).hexdigest
      status = sha == image.image_file_fingerprint ? 'ok' : 'fingerprint_mismatch'
      row.merge!('status' => status, 'sha' => sha, 'detected_content_type' => differing_detected_content_type(image, path))
      return row if dry_run

      # Skip the analyze job per image (it would download each file), read the header instead
      width, height = displayed_dimensions(path) || [image.width, image.height]

      blob = nil
      ApplicationRecord.transaction do
        File.open(path, 'rb') do |io|
          blob = ActiveStorage::Blob.create_and_upload!(
            io:,
            filename: image.user_file_name.presence || image.image_file_file_name,
            content_type: image.image_file_content_type,
            identify: false, # keep the legacy content type, differences are reported in the manifest
            metadata: { identified: true, analyzed: true, width:, height: }
          )
        end

        ActiveStorage::Attachment.create!(name: 'image_file', record: image, blob:)
        image.update_column(:image_file_fingerprint, sha) if status == 'fingerprint_mismatch'
      end

      row.merge('blob_id' => blob.id, 'blob_key' => blob.key)
    end

    # What Active Storage would identify the file as on upload (Marcel, from the file's magic bytes).
    # @return [String, nil] the detected content type, nil if it's the same as the legacy one
    def differing_detected_content_type(image, path)
      detected = File.open(path, 'rb') do |io|
        Marcel::MimeType.for(io, name: image.image_file_file_name, declared_type: image.image_file_content_type)
      end
      detected == image.image_file_content_type ? nil : detected
    end

    # Reads only the file header.
    # @return [Array, nil] [width, height] after EXIF orientation, nil if not readable as an image
    def displayed_dimensions(path)
      require 'vips'
      Image.dimensions_as_displayed(Vips::Image.new_from_file(path.to_s))
    rescue Vips::Error
      nil
    end

    # Appends to the CSV at path (headers only when new); yields nil when there's no path.
    def with_csv(path, headers)
      return yield(nil) if path.nil?

      write_headers = !File.exist?(path)
      CSV.open(path, 'a') do |csv|
        csv << headers if write_headers
        yield csv
      end
    end

    # @return [Hash] a report row
    def rewrite_short_url(short, images, tokens)
      row = { 'short_key' => short.unique_key, 'old_url' => short.url }

      return row.merge('status' => 'unrecognized') if (m = short.url.match(PAPERCLIP_URL)).nil?

      image_id = m[1..3].join.to_i
      row['image_id'] = image_id
      return row.merge('status' => 'image_missing') if (image = images[image_id]).nil?

      row['project_id'] = image.project_id
      return row.merge('status' => 'image_not_migrated') if !image.image_file.attached?
      return row.merge('status' => 'no_project_token') if (token = tokens[image.project_id]).blank?

      new_url = Shared::Api.image_file_long_url(image.sha, token, size: m[4] == 'original' ? nil : m[4])
      short.update_column(:url, new_url) if !dry_run
      row.merge('status' => 'rewritten', 'new_url' => new_url)
    end

    # @return [Integer, nil] the Image id in a Paperclip url's id partition
    def paperclip_image_id(url)
      (m = url.match(PAPERCLIP_URL)) && m[1..3].join.to_i
    end

    # Paperclip's :id_partition, e.g. 1234 -> 000/001/234
    def id_partition(id)
      format('%09d', id).scan(/\d{3}/).join('/')
    end
  end
end
