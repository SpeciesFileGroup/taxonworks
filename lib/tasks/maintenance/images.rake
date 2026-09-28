namespace :tw do

  # Tasks that auto-curate data
  namespace :maintenance do

    namespace :images do

      # See ActiveStorageMigration::Images, #5003. Re-runnable, copies (does not move) files.
      # rake tw:maintenance:images:migrate_to_active_storage dry_run=true manifest=/path/to/manifest.csv
      # Optionally limit to some images: ids=1,2,3 and/or project_id=13 (combined with AND)
      desc 'Copy Paperclip Image originals into Active Storage'
      task migrate_to_active_storage: [:environment] do
        manifest = ENV['manifest'].presence || Rails.root.join('tmp', "active_storage_image_migration_#{Time.current.strftime('%Y%m%d_%H%M%S')}.csv")
        dry_run = ENV['dry_run'] == 'true'
        paperclip_root = ENV['paperclip_root'].presence || Rails.root.join('public/system')

        scope = Image.all
        if ENV['ids'].present?
          ids = ENV['ids'].split(',').map(&:strip)
          raise 'ids must be a comma separated list of integers' if !ids.all? { |id| id.match?(/\A\d+\z/) }
          scope = scope.where(id: ids.map(&:to_i))
        end
        if ENV['project_id'].present?
          raise 'project_id must be an integer' if !ENV['project_id'].match?(/\A\d+\z/)
          scope = scope.where(project_id: ENV['project_id'].to_i)
        end

        puts Rainbow("#{dry_run ? 'DRY RUN, ' : ''}migrating #{scope.where.missing(:image_file_attachment).count} images from #{paperclip_root}, manifest: #{manifest}").blue

        counts = ActiveStorageMigration::Images.new(paperclip_root:, manifest_path: manifest, dry_run:).migrate_images(scope:)
        puts Rainbow(counts.inspect).green
      end

      # Run after migrate_to_active_storage.
      # rake tw:maintenance:images:rewrite_paperclip_short_urls dry_run=true
      desc 'Point shortened urls for Paperclip image files at the token sha url'
      task rewrite_paperclip_short_urls: [:environment] do
        dry_run = ENV['dry_run'] == 'true'

        counts = ActiveStorageMigration::Images.new(manifest_path: File::NULL, dry_run:).rewrite_shortened_urls
        puts Rainbow("#{dry_run ? 'DRY RUN ' : ''}#{counts.inspect}").green
      end

      # TODO: Capture raises on frequency stats vi Sqed::Error hopefully.
      # rake tw:maintenance:images:recalculate_sqed_boundaries project_id=20 id_start=1 id_end=999999
      desc 'Re-calculate the boundaries for Sqed depictions'
      task recalculate_sqed_boundaries: [:environment, :project_id, :id_start, :id_end] do |t|
        project_id = ENV['project_id']

        all = ENV['tw_sqed_calculate_all'] == 'true' ? true : false

        a = SqedDepiction.where(project_id: project_id).order(:id)

        a = a.where(result_boundary_coordinates: nil) unless all

        id_min = a.first.try(:id)
        id_max = a.last.try(:id)

        puts Rainbow("id range (all: #{all}) for project #{project_id} is #{id_min}-#{id_max}.").blue
        records = a.where('id > ?', @args[:id_start] - 1).where('id < ?', @args[:id_end] + 1)
        puts Rainbow("Processing #{records.count} sqed_depictions.").blue

        i = 0

        records.order(:id).in_groups_of(3, false) do |group|
          ApplicationRecord.transaction_with_retry do
            begin
              print Rainbow("Writing\n").bold
              group.each do |o|
                print " id: #{o.id}\n"
                o.preprocess
                i += 1
              end
              print Rainbow("...saved.\n").bold

            rescue Magick::ImageMagickError => e
              puts Rainbow("Error: #{e}. ImageMagick processing error. Current batch of 3 records not written, skipping.").red.bold
              next
            rescue RuntimeError => e
              puts Rainbow("Error: #{e}. Current batch of 3 records not written, skipping.").red.bold
              next
            end
          end
        end
      end

      desc 'Rotate images'
      task rotate_images: [:environment, :project_id, :user_id, :id_start, :id_end] do |t|
        raise TaxonWorks::Error, Rainbow('Specify rotate, like rotate=180').yellow if ENV['rotate'].blank?
        rotate = ENV['rotate'].to_i

        a = Image.where(project_id: @args[:project_id]).order(:id)

        records = a.where('id > ?', @args[:id_start] - 1).where('id < ?', @args[:id_end] + 1)

        puts Rainbow("Processing #{records.count} images.").blue

        i = 0

        begin
          print Rainbow("Rotating\n").bold
          records.order(:id).find_each do |i|
            ApplicationRecord.transaction do
              original_file = i.image_file.path(:original)
              puts Rainbow(i.id.to_s + ': ' + original_file).purple

              temp_original = original_file + '.tmp'

              FileUtils.cp(original_file, temp_original)

              begin
                j = Magick::Image::read(original_file).first

                jr = j.rotate(rotate)

                j.destroy! # free memory/cache

                File.delete(original_file)
                jr.write(original_file)
                jr.destroy! # free memory/cache
              rescue
                FileUtils.cp(temp_original, original_file)
                raise
              ensure
                File.delete(temp_original) if File.exist?(temp_original)
              end

              i.image_file.reprocess!
            rescue
              raise
            end
          end
        end
      end
    end
  end
end
