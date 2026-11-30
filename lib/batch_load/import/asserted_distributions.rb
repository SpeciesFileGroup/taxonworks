module BatchLoad

  class Import::AssertedDistributions < BatchLoad::Import

    attr_accessor :data_origin

    # @return [Boolean]
    #   whether a line's citation is original when its is_original is blank,
    #   unless its asserted distribution already has an original citation (in
    #   the database or from an earlier line)
    attr_accessor :is_original_default

    # @param [Hash] args
    def initialize(data_origin: nil, is_original_default: nil, **args)
      @data_origin = data_origin
      @is_original_default =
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
        original = BatchLoad::ColumnResolver.boolean(row, 'is_original')
        pages = row['pages']&.strip.presence

        rp.parse_errors += unresolved_messages(o, 'OTU')
        rp.parse_errors += unresolved_messages(g, 'geographic area')
        rp.parse_errors += unresolved_messages(s, 'source')
        rp.parse_errors += original.error_messages
        next if rp.has_parse_errors?

        cited = cited_object(o.item, g.item)
        source = s.item

        # The checkbox fills a blank is_original only where it can't make a
        # second original citation.
        is_original = original.item
        if is_original.nil?
          is_original = @is_original_default && cited.original_by.nil?
        end

        if (by = cited.cited_by(source))
          rp.parse_errors << already_cited_message(by)
        elsif is_original && (by = cited.original_by)
          rp.parse_errors << original_already_given_message(by)
        else
          add_citation(rp, cited, o.item, g.item, source, pages:, is_original:)
          cited.cite(i, source, is_original:)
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

    # Some resolvers leave nothing resolved without saying why (e.g. no
    # source column filled in, or a DOI matching no source).
    # @param result [BatchLoad::ColumnResolver::Result]
    # @return [Array<String>]
    def unresolved_messages(result, name)
      return [] if result.resolvable?

      result.error_messages.presence || ["No #{name} could be resolved."]
    end

    # @return [Hash]
    #   [object type, object id, shape type, shape id] => BatchLoad::CitedObject
    def cited_objects
      @cited_objects ||= {}
    end

    # @return [BatchLoad::CitedObject]
    #   for the object/shape pair; its object is the present asserted
    #   distribution in the database, or the one built by an earlier line
    def cited_object(object, shape)
      key = [
        object.class.base_class.name, object.id,
        shape.class.base_class.name, shape.id
      ]
      cited_objects[key] ||= BatchLoad::CitedObject.new(
        AssertedDistribution.where(
          project_id: @project_id,
          asserted_distribution_object: object,
          asserted_distribution_shape: shape,
          is_absent: [false, nil]
        ).first
      )
    end

    # @param by [Integer, BatchLoad::CitedObject::DATABASE]
    def already_cited_message(by)
      if by == BatchLoad::CitedObject::DATABASE
        'Source is already cited on the existing ' \
          'asserted distribution for this OTU and area.'
      else
        "Duplicates the OTU, area and source of line #{by}."
      end
    end

    # @param by [Integer, BatchLoad::CitedObject::DATABASE]
    def original_already_given_message(by)
      if by == BatchLoad::CitedObject::DATABASE
        'The existing asserted distribution for this ' \
          'OTU and area already has an original citation.'
      else
        "Line #{by} already gives the original citation for this OTU and area."
      end
    end

    # The line's objects: a new asserted distribution created with the
    # line's citation, or, when the pair already has one, just the citation.
    def add_citation(rp, cited, object, shape, source, pages:, is_original:)
      if cited.object
        rp.objects[:citations] = [
          detached_citation(cited.object, source, pages:, is_original:)
        ]
      else
        cited.object = AssertedDistribution.new(
          asserted_distribution_object: object,
          asserted_distribution_shape: shape,
          project_id: @project_id,
          by: @user
        )
        cited.object.citations.build(
          source:,
          pages:,
          is_original: is_original || nil,
          project_id: @project_id,
          by: @user
        )
        rp.objects[:asserted_distributions] = [cited.object]
      end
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
  end
end

