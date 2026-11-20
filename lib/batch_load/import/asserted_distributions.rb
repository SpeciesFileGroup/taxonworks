module BatchLoad

  class Import::AssertedDistributions < BatchLoad::Import

    attr_accessor :asserted_distributions

    attr_accessor :data_origin

    # @return [Boolean]
    #   whether the citation of a new asserted distribution is original when
    #   its line's is_original is blank
    attr_accessor :is_original_default

    IS_ORIGINAL_TRUE_VALUES = %w{t true 1}.freeze
    IS_ORIGINAL_FALSE_VALUES = %w{f false 0}.freeze

    # @param [Hash] args
    def initialize(data_origin: nil, is_original_default: nil, **args)
      @asserted_distributions = {}
      @data_origin            = data_origin
      @is_original_default    =
        ActiveModel::Type::Boolean.new.cast(is_original_default) ? true : false
      super(**args)
    end

    # when this routine is invoked, the following class variables must be instantiated:
    #   @project_id
    #   @user
    #   @data_origin: one of:
    #                       ["gadm", "SFG", "ne_states", "country_names_and_code_elements",
    #                         "ne_countries", "tdwg_l3", "tdwg_l2", "tdwg_l1", "tdwg_l4"]
    # @return [Integer]
    def build_asserted_distributions
      i = 0
      csv.each do |row|
        i += 1

        row.push('user_id' => @user_id)
        row.push('project_id' => @project_id)

        rp = BatchLoad::RowParse.new
        @processed_rows[i] = rp

        o = BatchLoad::ColumnResolver.otu(row)
        s = BatchLoad::ColumnResolver.source(row)
        g = BatchLoad::ColumnResolver.shape(row, @data_origin)

        is_original = is_original_column(row)
        pages = row['pages']&.strip.presence

        if !o.resolvable? || !s.resolvable? || !g.resolvable? || is_original == :unrecognized
          rp.parse_errors += o.error_messages if !o.resolvable?
          rp.parse_errors += g.error_messages if !g.resolvable?
          rp.parse_errors += s.error_messages if !s.resolvable?
          if is_original == :unrecognized
            rp.parse_errors << "Unrecognized is_original value '#{row['is_original'].strip}'."
          end
          next
        end

        pair_key = [o.item.class.base_class.name, o.item.id, g.item.class.base_class.name, g.item.id]
        citation_key = pair_key + [s.item.id]
        asserted_distribution = existing_asserted_distribution(pair_key, o.item, g.item)

        # The checkbox only applies to the citation a new asserted
        # distribution is created with.
        is_original = @is_original_default if is_original.nil? && asserted_distribution.nil?

        if line = line_citing[citation_key]
          rp.parse_errors << "Duplicates the OTU, area and source of line #{line}."
        elsif already_cited_in_database?(asserted_distribution, s.item)
          rp.parse_errors << 'Source is already cited on the existing ' \
            'asserted distribution for this OTU and area.'
        elsif is_original && (line = line_originally_citing[pair_key])
          rp.parse_errors << "Line #{line} already gives the original " \
            'citation for this OTU and area.'
        elsif is_original && originally_cited_in_database?(asserted_distribution)
          rp.parse_errors << 'The existing asserted distribution for this ' \
            'OTU and area already has an original citation.'
        elsif asserted_distribution
          # A new source for an asserted distribution already in the database
          # or built by an earlier line.
          rp.objects[:citations] = [
            detached_citation(asserted_distribution, s.item, pages:, is_original:)
          ]
        else
          asserted_distribution = AssertedDistribution.new(
            asserted_distribution_object: o.item,
            asserted_distribution_shape: g.item,
            project_id: @project_id,
            by: @user
          )
          asserted_distribution.citations.build(
            source: s.item,
            pages:,
            is_original: is_original || nil,
            project_id: @project_id,
            by: @user
          )
          rp.objects[:asserted_distributions] = [asserted_distribution]
          @asserted_distributions[pair_key] = asserted_distribution
        end

        if rp.parse_errors.empty?
          line_citing[citation_key] = i
          line_originally_citing[pair_key] = i if is_original
        end
      end
      @total_lines = i
    end

    # @return [Boolean]
    def build
      if valid?
        build_asserted_distributions
        @processed = true
      end
    end

    # @return [Integer]
    def asserted_distributions_created
      persisted_count(:asserted_distributions)
    end

    # @return [Integer]
    #   each new asserted distribution is saved with its origin citation
    def citations_created
      asserted_distributions_created + persisted_count(:citations)
    end

    private

    # @return [Integer]
    def persisted_count(type)
      processed_rows.values.sum do |rp|
        Array(rp.objects[type]).count(&:persisted?)
      end
    end

    # @return [Hash]
    #   [object type, object id, shape type, shape id, source id] => first line using it
    def line_citing
      @line_citing ||= {}
    end

    # @return [Hash]
    #   [object type, object id, shape type, shape id] => line giving the
    #   original citation
    def line_originally_citing
      @line_originally_citing ||= {}
    end

    # @return [true, false, nil, :unrecognized]
    #   nil when blank
    def is_original_column(row)
      value = row['is_original']&.strip
      return nil if value.blank?

      case value.downcase
      when *IS_ORIGINAL_TRUE_VALUES
        true
      when *IS_ORIGINAL_FALSE_VALUES
        false
      else
        :unrecognized
      end
    end

    # @return [Boolean]
    def originally_cited_in_database?(asserted_distribution)
      return false unless asserted_distribution&.persisted?

      asserted_distribution.citations.where(is_original: true).exists?
    end

    # Any citation of the source counts, with or without pages.
    # Checked here, rather than left to Citation validation, because it's
    # stricter (see below), and to report a clear parse error.
    # @return [Boolean]
    def already_cited_in_database?(asserted_distribution, source)
      return false unless asserted_distribution&.persisted?

      # Stricter than Citation's uniqueness validation (scoped to pages), since
      # a page-less citation next to a paged one of the same source is
      # probably not useful.
      asserted_distribution.citations.where(source:).exists?
    end

    # The citation for the file line being built, on an existing asserted
    # distribution (in the database, or built by an earlier line, and so
    # saved first). The asserted distribution isn't told about the citation,
    # so the citation can't affect that asserted distribution's validity or
    # save; it's validated, saved, and reported on its own line. (The
    # citation still validates the asserted distribution it cites.)
    # @return [Citation]
    def detached_citation(asserted_distribution, source, pages:, is_original:)
      citation = Citation.new(
        citation_object: asserted_distribution,
        source:,
        pages:,
        is_original: is_original || nil,
        project_id: @project_id,
        by: @user
      )
      # Assigning citation_object adds the citation to the asserted
      # distribution's in-memory citations (has_many_inversing); undo that.
      # The citation is unsaved, so this only removes it from memory.
      asserted_distribution.citations.delete(citation)
      citation
    end

    # @return [AssertedDistribution, nil]
    #   the (present) asserted distribution for the object/shape pair, built
    #   on an earlier line or already in the database
    def existing_asserted_distribution(pair_key, object, shape)
      @asserted_distributions[pair_key] ||= AssertedDistribution.where(
        project_id: @project_id,
        asserted_distribution_object: object,
        asserted_distribution_shape: shape,
        is_absent: [false, nil]
      ).first
    end
  end
end

