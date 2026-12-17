# Prepares Images for batch download.
#
# Groups images by size and provides preview data for the UI.
# Uses Export::FileGrouper for size-based grouping.
#
# Authored with assistance from Claude (Anthropic)
module Export
  module Packagers
    class Images
      attr_reader :query_params, :project_id

      def initialize(query_params:, project_id:)
        @query_params = query_params
        @project_id = project_id
        @file_grouper = Export::FileGrouper.new
        @file_available_cache = {}
      end

      def preview(max_bytes:)
        return empty_preview if image_ids.empty?

        images = images_for_query
        groups = group_entries(images, max_bytes)
        group_map = @file_grouper.build_group_map(
          groups: groups,
          id_extractor: ->(image) { image.id }
        )

        {
          images: serialize_images(images, group_map),
          groups: serialize_groups(groups)
        }
      end

      def groups(max_bytes:)
        return [] if image_ids.empty?

        group_entries(images_for_query, max_bytes)
      end

      def file_available?(image)
        @file_available_cache.fetch(image.id) do
          @file_available_cache[image.id] = image.image_file_available?
        end
      end

      def stream(entries:, zip_streamer:, group_index:)
        Export::ZipStreamer.new.stream(
          entries: entries,
          zip_streamer: zip_streamer,
          file_stream: ->(img, sink) { stream_file(img, sink) },
          file_name: ->(img) { img.image_file.filename.to_s },
          entry_id: ->(img) { img.id },
          logger_prefix: 'Images packager',
          on_entry: method(:add_manifest_row),
          after_stream: ->(zip, rows, written) {
            write_manifest(zip, rows, written, group_index: group_index)
          }
        )
      end

      private

      def images_for_query
        Image.where(project_id: project_id)
          .where(id: image_ids)
          .with_attached_image_file
          .order(:id)
      end

      def group_entries(images, max_bytes)
        @file_grouper.group(
          items: images.to_a,
          max_bytes: max_bytes,
          size_extractor: ->(image) {
            file_available?(image) ? image.image_file.byte_size : 0
          }
        )
      end

      def serialize_images(images, group_map)
        images.map.with_index(1) do |image, index| # 1-based for UI display
          {
            id: image.id,
            index: index,
            group_index: group_map[image.id],
            size: image.image_file.byte_size,
            name: image.image_file.filename.to_s,
            content_type: image.image_file.content_type,
            width: image.width,
            height: image.height,
            url: Rails.application.routes.url_helpers.file_image_path(image),
            thumb_url: Rails.application.routes.url_helpers.file_image_path(image, size: :thumb),
            available: file_available?(image)
          }
        end
      end

      def serialize_groups(groups)
        groups.map.with_index do |group, index|
          available_images = group.select { |image| file_available?(image) }
          {
            index:,
            size: available_images.sum { |image| image.image_file.byte_size },
            image_ids: group.map(&:id),
            available_count: available_images.length
          }
        end
      end

      def stream_file(image, sink)
        raise "File missing for image #{image.id}" if !file_available?(image)
        image.image_file.download { |chunk| sink.write(chunk) }
      end

      def add_manifest_row(image, name, rows)
        rows << [
          image.id,
          name,
          image.image_file.byte_size,
          image.width,
          image.height
        ]
      end

      def write_manifest(zip, rows, written, group_index:)
        return if !written || rows.empty?

        zip.write_deflated_file("images-#{group_index + 1}.tsv") do |sink|
          sink.write("image_id\tfilename\tfile_size_bytes\twidth\theight\n")
          rows.each do |row|
            sink.write("#{row.join("\t")}\n")
          end
        end
      end

      def image_ids
        Array(query_params[:image_id]).flatten.compact.map(&:to_i).uniq
      end

      def empty_preview
        {
          images: [],
          groups: []
        }
      end
    end
  end
end
