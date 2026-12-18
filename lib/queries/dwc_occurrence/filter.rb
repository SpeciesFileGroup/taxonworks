module Queries
  module DwcOccurrence

    # Keep this minimal, in pricinple filtering should be done on the base objects, not the core here.
    class Filter < Query::Filter

      OCCURRENCE_SOURCES =
        %w{ asserted_distribution collection_object field_occurrence }.freeze

      ATTRIBUTES = ::DwcOccurrence.column_names.reject{ |c|
        %w{
          id project_id created_by_id updated_by_id created_at updated_at
          rebuild_set
        }.include?(c)
      }.map(&:to_sym).freeze

      include Queries::Helpers
      include Queries::Concerns::Users
      include Queries::Concerns::Attributes

      PARAMS = [
        *Queries::Concerns::Attributes.params,
        *ATTRIBUTES,
        # !! Don't add :otu_id, it's available through ATTRIBUTES (the
        # !! `otu_id` column); a second definition would share its accessor.
        :dwc_occurrence_id,
        :person_id,
        :taxon_name_id,
        :empty_rank,

        empty_rank: [],
        dwc_occurrence_id: [],
        person_id: [],
        taxon_name_id: []
      ].inject([{}]){|ary, k| k.is_a?(Hash) ? ary.last.merge!(k) : ary.unshift(k); ary}.freeze

      # @param dwc_occurrence_id [Integer, Array, nil]
      #   the TW native id, *not* the occurrenceID
      attr_accessor :dwc_occurrence_id

      attr_accessor :person_id
      attr_accessor :taxon_name_id

      # @return [Array]
      #   of labels of ranks in DwcOccurrence
      attr_accessor :empty_rank

      def initialize(query_params)
        super

        @dwc_occurrence_id = params[:dwc_occurrence_id]

        @person_id = params[:person_id]
        @taxon_name_id = params[:taxon_name_id]

        @empty_rank = params[:empty_rank]

        set_attributes_params(params)
      end

      def empty_rank
        [@empty_rank].flatten.compact
      end

      def dwc_occurrence_id
        [@dwc_occurrence_id].flatten.compact
      end

      def person_id
        [@person_id].flatten.compact
      end

      def taxon_name_id
        [@taxon_name_id].flatten.compact
      end

      def dwc_occurrence_id_facet
        return nil if dwc_occurrence_id.empty?
        table[:id].in(dwc_occurrence_id)
      end

      def empty_rank_facet
        return nil if empty_rank.empty?

        q = table[empty_rank.shift].eq(nil)

        empty_rank.each do |r|
          q = q.and(table[r].eq(nil))
        end

        q
      end

      # The CollectionObject and FieldOccurrence filter params, one per role,
      # that `person_id` matches on. A FieldOccurrence has observers, not collectors,
      # but they're stored as Collector roles on its collecting event.
      PERSON_ROLE_PARAMS = %i[determiner_id georeferencer_id collector_id].freeze

      # Unions occurrence ids, not DwcOccurrence rows: de-duplicating whole
      # (wide) DwcOccurrence rows doubled the time of this facet. The two
      # classes' DwcOccurrences are disjoint, so they need no de-duplication.
      def person_id_facet
        return nil if person_id.empty?

        dwc_ids = [::CollectionObject, ::FieldOccurrence].map do |klass|
          ::DwcOccurrence
            .where(dwc_occurrence_object_type: klass.name)
            .where("dwc_occurrences.dwc_occurrence_object_id IN (#{ids_with_person_in_role(klass)})")
            .select(:id)
            .to_sql
        end

        ::DwcOccurrence.where("dwc_occurrences.id IN (#{dwc_ids.join(' UNION ALL ')})")
      end

      # @param klass [Class] an occurrence class with a `Queries::<Class>::Filter`
      # @return [String]
      #   SQL for the ids of `klass` records its filter matches on any of
      #   `PERSON_ROLE_PARAMS`; the filters get this filter's project scope,
      #   including none (`project_id: false`)
      def ids_with_person_in_role(klass)
        queries = PERSON_ROLE_PARAMS.map do |param|
          "::Queries::#{klass.name}::Filter".constantize.new(
            param => person_id, project_id: sub_filter_project_id
          ).all.select(:id).to_sql
        end

        queries.join(' UNION ')
      end

      def taxon_name_id_facet
        return nil if taxon_name_id.empty?

        queries = OCCURRENCE_SOURCES.map do |k|
          ::Queries::DwcOccurrence::Filter.new(
            "#{k}_query": {
              taxon_name_query: {
                taxon_name_id:,
                descendants: false, # include self
                synonymify: true
              }
            }
          ).all
        end

        ::Queries.union(
          ::DwcOccurrence, queries
        )
      end

      def otu_query_facet
        return nil if otu_query.nil?

        filter_params = { otu_query: otu_query.params }
        queries = OCCURRENCE_SOURCES.map do |k|
          source_query = "::Queries::#{k.classify}::Filter".constantize.new(filter_params).all
          cte_name = "query_otu_#{k}"

          ::DwcOccurrence
            .with(cte_name => source_query.unscope(:select).select(:id))
            .select(:id, :dwc_occurrence_object_type, :dwc_occurrence_object_id)
            .joins("JOIN #{cte_name} AS #{cte_name}1 ON dwc_occurrences.dwc_occurrence_object_id = #{cte_name}1.id AND dwc_occurrences.dwc_occurrence_object_type = '#{k.classify}'")
            .distinct
        end

        ::Queries.union(
          ::DwcOccurrence, queries
        )
      end

      def asserted_distribution_query_facet
        return nil if asserted_distribution_query.nil?
        s = 'WITH query_ad_dwco AS (' + asserted_distribution_query.all.unscope(:select).select(:id).to_sql + ') ' +
          ::DwcOccurrence
          .select(:id, :dwc_occurrence_object_type, :dwc_occurrence_object_id)
          .joins("JOIN query_ad_dwco as query_ad_dwco1 on dwc_occurrences.dwc_occurrence_object_id = query_ad_dwco1.id
                      AND dwc_occurrences.dwc_occurrence_object_type = 'AssertedDistribution'")
          .to_sql

        ::DwcOccurrence.from('(' + s + ') as dwc_occurrences').distinct
      end

      def collection_object_query_facet
        return nil if collection_object_query.nil?
        s = ::DwcOccurrence.with(query_co_dwco: collection_object_query.all.unscope(:select).select(:id))
          .select(:id, :dwc_occurrence_object_type, :dwc_occurrence_object_id)
          .joins("JOIN query_co_dwco as query_co_dwco1 on dwc_occurrences.dwc_occurrence_object_id = query_co_dwco1.id
                  AND dwc_occurrences.dwc_occurrence_object_type = 'CollectionObject'").to_sql

        ::DwcOccurrence.from('(' + s + ') as dwc_occurrences').distinct
      end

      def field_occurrence_query_facet
        return nil if field_occurrence_query.nil?
        s = 'WITH query_fo_dwco AS (' + field_occurrence_query.all.unscope(:select).select(:id).to_sql + ') ' +
          ::DwcOccurrence
          .select(:id, :dwc_occurrence_object_type, :dwc_occurrence_object_id)
          .joins('JOIN query_fo_dwco as query_fo_dwco1 on dwc_occurrences.dwc_occurrence_object_id = query_fo_dwco1.id' \
                   " AND dwc_occurrences.dwc_occurrence_object_type = 'FieldOccurrence'").to_sql

        ::DwcOccurrence.from('(' + s + ') as dwc_occurrences').distinct
      end

      def collecting_event_query_facet
        return nil if collecting_event_query.nil?
        s = 'WITH query_ce_dwco AS (' + collecting_event_query.all.unscope(:select).select(:id).to_sql + ') ' +
          ::DwcOccurrence
          .select(:id, :dwc_occurrence_object_type, :dwc_occurrence_object_id)
          .joins("JOIN collection_objects co on co.id = dwc_occurrences.dwc_occurrence_object_id AND dwc_occurrences.dwc_occurrence_object_type = 'CollectionObject'")
          .joins('JOIN query_ce_dwco as query_ce_dwco1 on co.collecting_event_id = query_ce_dwco1.id')
          .to_sql

        ::DwcOccurrence.from('(' + s + ') as dwc_occurrences').select(:id).distinct
      end

      def merge_clauses
        [
          asserted_distribution_query_facet,
          collecting_event_query_facet,
          collection_object_query_facet,
          field_occurrence_query_facet,
          otu_query_facet,
          person_id_facet,
          taxon_name_id_facet
        ]
      end

      def and_clauses
        [
          empty_rank_facet,
          dwc_occurrence_id_facet
        ]
      end
    end
  end
end
