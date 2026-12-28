require 'rails_helper'

describe ActiveStorageMigration::Images, type: :model, group: [:images] do
  let(:paperclip_root) { Pathname.new(Dir.mktmpdir) }
  let(:manifest_path) { paperclip_root.join('manifest.csv') }
  let(:tiny) { Rails.root.join('spec/files/images/tiny.png') }
  let(:tiny_sha) { '00ec7e524efd83ab3533c47bcb659bf6' } # md5sum spec/files/images/tiny.png

  let(:migrator) { described_class.new(paperclip_root:, manifest_path:) }

  after { FileUtils.rm_rf(paperclip_root) }

  # Turns a freshly created (Active Storage) Image back into a Paperclip-era one:
  # no attachment, Paperclip columns set, original at the Paperclip path.
  def legacy_image(source: tiny, fingerprint: tiny_sha, project_id: Current.project_id)
    image = FactoryBot.create(:tiny_random_image, project_id:)
    image.image_file_attachment.delete
    image.update_columns(
      image_file_file_name: 'legacy.png',
      image_file_content_type: 'image/png',
      image_file_fingerprint: fingerprint
    )
    path = migrator.paperclip_path(image)
    FileUtils.mkdir_p(File.dirname(path))
    FileUtils.cp(source, path)
    Image.find(image.id)
  end

  specify '#paperclip_path uses the Paperclip id partition' do
    image = Image.new(id: 1234, image_file_file_name: 'a.png')
    expect(migrator.paperclip_path(image).to_s).to eq(paperclip_root.join('images/image_files/000/001/234/original/a.png').to_s)
  end

  context 'migrating images' do
    specify 'attaches the original' do
      image = legacy_image
      migrator.migrate_images
      image.reload
      expect(image.image_file.attached?).to be_truthy
      expect(image.image_file.download).to eq(File.binread(tiny))
    end

    specify 'the attachment is findable by sha' do
      image = legacy_image
      migrator.migrate_images
      expect(Image.with_sha(tiny_sha)).to contain_exactly(image)
    end

    specify 'keeps the Paperclip original (copy, not move)' do
      image = legacy_image
      migrator.migrate_images
      expect(File.exist?(migrator.paperclip_path(image))).to be_truthy
    end

    specify 'blob is pre-analyzed from the file header' do
      image = legacy_image
      migrator.migrate_images
      metadata = image.reload.image_file.blob.metadata
      expect(metadata['analyzed']).to be_truthy
      expect([metadata['width'], metadata['height']]).to eq([18, 18]) # tiny.png, the columns are from another file
    end

    specify 'blob metadata has the displayed dimensions of an EXIF rotated original' do
      rotated = Spec::Support::Utilities::Files.generate_vips_image(file_name: 'rotated.jpg', x: 40, y: 20, orientation: 6)
      image = legacy_image(source: rotated, fingerprint: Digest::MD5.file(rotated).hexdigest)
      image.update_columns(width: 40, height: 20)
      migrator.migrate_images
      expect(image.reload.image_file.blob.metadata.values_at('width', 'height')).to eq([20, 40])
    end

    specify 'blob metadata falls back to the image columns when the file is not readable as an image' do
      image = legacy_image
      File.binwrite(migrator.paperclip_path(image), 'not an image')
      image.update_columns(image_file_fingerprint: Digest::MD5.hexdigest('not an image'), width: 30, height: 20)
      migrator.migrate_images
      expect(image.reload.image_file.blob.metadata.values_at('width', 'height')).to eq([30, 20])
    end

    specify 'blob filename is the user file name' do
      image = legacy_image
      image.update_column(:user_file_name, 'Original Name.png')
      migrator.migrate_images
      expect(image.reload.image_file.filename.to_s).to eq('Original Name.png')
    end

    specify 'skips images that are already attached' do
      image = FactoryBot.create(:valid_image)
      blob_id = image.image_file.blob.id
      migrator.migrate_images
      expect(image.reload.image_file.blob.id).to eq(blob_id)
      expect(File.exist?(manifest_path) ? File.read(manifest_path) : '').not_to include(",#{image.id},")
    end

    specify 'is re-runnable' do
      legacy_image
      migrator.migrate_images
      expect { described_class.new(paperclip_root:, manifest_path:).migrate_images }.not_to change { ActiveStorage::Blob.count }
    end

    specify 'migrates duplicates within a project (legacy data)' do
      a = legacy_image
      b = legacy_image
      migrator.migrate_images
      expect(a.reload.image_file.attached? && b.reload.image_file.attached?).to be_truthy
    end

    specify 'missing file is reported and left unattached' do
      image = legacy_image
      File.delete(migrator.paperclip_path(image))
      migrator.migrate_images
      expect(image.reload.image_file.attached?).to be_falsey
      expect(manifest_rows.find { |r| r['image_id'] == image.id.to_s }['status']).to eq('missing_file')
    end

    specify 'fingerprint mismatch is reported and the fingerprint corrected' do
      image = legacy_image(fingerprint: 'f' * 32)
      migrator.migrate_images
      expect(manifest_rows.find { |r| r['image_id'] == image.id.to_s }['status']).to eq('fingerprint_mismatch')
      expect(image.reload.image_file_fingerprint).to eq(tiny_sha)
    end

    context 'content type' do
      specify 'the legacy content type is kept' do
        image = legacy_image
        image.update_column(:image_file_content_type, 'image/jpeg') # the file is a png
        migrator.migrate_images
        expect(image.reload.image_file.content_type).to eq('image/jpeg')
      end

      specify 'a detected content type that differs is reported' do
        image = legacy_image
        image.update_column(:image_file_content_type, 'image/jpeg')
        migrator.migrate_images
        expect(manifest_rows.find { |r| r['image_id'] == image.id.to_s }['detected_content_type']).to eq('image/png')
      end

      specify 'a detected content type that agrees is not reported' do
        image = legacy_image
        migrator.migrate_images
        expect(manifest_rows.find { |r| r['image_id'] == image.id.to_s }['detected_content_type']).to be_nil
      end

      specify 'differences are counted' do
        legacy_image.update_column(:image_file_content_type, 'image/jpeg')
        legacy_image(source: Spec::Support::Utilities::Files.generate_tiny_random_png, fingerprint: nil)
        expect(migrator.migrate_images).to include('detected_content_type_differs' => 1)
      end

      specify 'differences are reported on a dry run' do
        image = legacy_image
        image.update_column(:image_file_content_type, 'image/jpeg')
        described_class.new(paperclip_root:, manifest_path:, dry_run: true).migrate_images
        expect(manifest_rows.find { |r| r['image_id'] == image.id.to_s }['detected_content_type']).to eq('image/png')
      end
    end

    specify 'manifest row for a migrated image' do
      image = legacy_image
      migrator.migrate_images
      row = manifest_rows.find { |r| r['image_id'] == image.id.to_s }
      expect(row.to_h).to include(
        'status' => 'ok',
        'sha' => tiny_sha,
        'blob_key' => image.reload.image_file.key,
        'paperclip_path' => migrator.paperclip_path(image).to_s
      )
    end

    specify 'dry run changes nothing' do
      image = legacy_image
      described_class.new(paperclip_root:, manifest_path:, dry_run: true).migrate_images
      expect(image.reload.image_file.attached?).to be_falsey
    end
  end

  context 'rewriting shortened urls' do
    let(:project) { Project.find(Current.project_id) }
    before { project.update_column(:api_access_token, 'tok123') }

    def legacy_short_url(image, style)
      partition = format('%09d', image.id).scan(/\d{3}/).join('/')
      Shortener::ShortenedUrl.generate("http://example.org/system/images/image_files/#{partition}/#{style}/legacy.png?1600000000")
    end

    specify 'original becomes the token sha url' do
      image = legacy_image
      migrator.migrate_images
      short = legacy_short_url(image, 'original')
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq(Shared::Api.image_file_long_url(tiny_sha, 'tok123'))
    end

    specify 'thumb keeps its size' do
      image = legacy_image
      migrator.migrate_images
      short = legacy_short_url(image, 'thumb')
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq(Shared::Api.image_file_long_url(tiny_sha, 'tok123', size: :thumb))
    end

    specify 'keeps the short key' do
      image = legacy_image
      migrator.migrate_images
      short = legacy_short_url(image, 'medium')
      key = short.unique_key
      migrator.rewrite_shortened_urls
      expect(short.reload.unique_key).to eq(key)
    end

    specify 'leaves urls for unmigrated images alone' do
      image = legacy_image
      short = legacy_short_url(image, 'original')
      url = short.url
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq(url)
    end

    specify 'leaves urls alone when the project has no token' do
      project.update_column(:api_access_token, nil)
      image = legacy_image
      migrator.migrate_images
      short = legacy_short_url(image, 'original')
      url = short.url
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq(url)
    end

    specify 'leaves unrelated urls alone' do
      short = Shortener::ShortenedUrl.generate('http://example.org/otus/1')
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq('http://example.org/otus/1')
    end

    specify 'dry run changes nothing' do
      image = legacy_image
      migrator.migrate_images
      short = legacy_short_url(image, 'original')
      url = short.url
      described_class.new(paperclip_root:, manifest_path:, dry_run: true).rewrite_shortened_urls
      expect(short.reload.url).to eq(url)
    end

    specify 'relative (host-less) urls are rewritten' do
      image = legacy_image
      migrator.migrate_images
      partition = format('%09d', image.id).scan(/\d{3}/).join('/')
      short = Shortener::ShortenedUrl.generate("/system/images/image_files/#{partition}/original/legacy.png?1600000000")
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq(Shared::Api.image_file_long_url(tiny_sha, 'tok123'))
    end

    specify 'urls for a destroyed image are left alone' do
      short = Shortener::ShortenedUrl.generate('/system/images/image_files/999/999/999/original/gone.png?1600000000')
      migrator.rewrite_shortened_urls
      expect(short.reload.url).to eq('/system/images/image_files/999/999/999/original/gone.png?1600000000')
    end

    specify 'counts by status' do
      a = legacy_image
      b = legacy_image
      migrator.migrate_images
      legacy_short_url(a, 'original')
      legacy_short_url(b, 'thumb')
      legacy_short_url(legacy_image, 'medium') # not migrated
      Shortener::ShortenedUrl.generate('/system/images/image_files/999/999/999/original/gone.png')
      expect(migrator.rewrite_shortened_urls).to include(
        'rewritten' => 2, 'image_not_migrated' => 1, 'image_missing' => 1
      )
    end

    specify 'results do not depend on the batch size' do
      images = 3.times.map { legacy_image }
      migrator.migrate_images
      shorts = images.map { |i| legacy_short_url(i, 'original') }
      migrator.rewrite_shortened_urls(batch_size: 2)
      expect(shorts.map { |s| s.reload.url }).to all(include('/api/v1/images/file/sha/'))
    end

    specify 'is re-runnable, e.g. after more images are migrated' do
      image = legacy_image
      short = legacy_short_url(image, 'original')
      expect(migrator.rewrite_shortened_urls).to include('image_not_migrated' => 1)
      migrator.migrate_images
      expect(migrator.rewrite_shortened_urls).to include('rewritten' => 1)
      expect(migrator.rewrite_shortened_urls).not_to include('rewritten')
      expect(short.reload.url).to eq(Shared::Api.image_file_long_url(tiny_sha, 'tok123'))
    end

    context 'report' do
      let(:report_path) { paperclip_root.join('short_urls.csv') }

      def report_rows
        CSV.read(report_path, headers: true)
      end

      specify 'a row per short url, with what was done' do
        image = legacy_image
        migrator.migrate_images
        short = legacy_short_url(image, 'thumb')
        old_url = short.url
        migrator.rewrite_shortened_urls(report_path:)
        expect(report_rows.map(&:to_h)).to contain_exactly(
          'short_key' => short.unique_key, 'status' => 'rewritten', 'image_id' => image.id.to_s,
          'project_id' => image.project_id.to_s, 'old_url' => old_url,
          'new_url' => Shared::Api.image_file_long_url(tiny_sha, 'tok123', size: :thumb)
        )
      end

      specify 'skipped urls are reported without a new url' do
        image = legacy_image # not migrated
        legacy_short_url(image, 'original')
        migrator.rewrite_shortened_urls(report_path:)
        row = report_rows.first
        expect([row['status'], row['new_url']]).to eq(['image_not_migrated', nil])
      end

      specify 'a dry run reports the new url it would write' do
        image = legacy_image
        migrator.migrate_images
        legacy_short_url(image, 'original')
        described_class.new(paperclip_root:, manifest_path:, dry_run: true).rewrite_shortened_urls(report_path:)
        expect(report_rows.first['new_url']).to eq(Shared::Api.image_file_long_url(tiny_sha, 'tok123'))
      end
    end
  end

  def manifest_rows
    CSV.read(manifest_path, headers: true)
  end
end
