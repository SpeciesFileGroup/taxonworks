module Export
  module Packagers
    # Builds the filename for one packager zip, e.g.
    #   TaxonWorks-images_download-20261216T143052-1_of_3.zip
    #
    # The timestamp is ISO 8601 basic format. It is normally supplied by the
    # browser so it is in the user's local time; anything not matching the
    # expected format falls back to server time.
    module ZipFilename
      TIMESTAMP_FORMAT = /\A\d{8}T\d{6}\z/

      # @param prefix [String]
      # @param index [Integer] 1-based group number
      # @param total [Integer] number of groups
      # @param client_timestamp [String, nil] e.g. '20261216T143052'
      # @return [String]
      def self.build(prefix:, index:, total:, client_timestamp: nil)
        timestamp = client_timestamp.to_s
        if !timestamp.match?(TIMESTAMP_FORMAT)
          timestamp = Time.zone.now.strftime('%Y%m%dT%H%M%S')
        end

        Zaru.sanitize!("#{prefix}-#{timestamp}-#{index}_of_#{total}.zip")
          .gsub(' ', '_')
      end
    end
  end
end
