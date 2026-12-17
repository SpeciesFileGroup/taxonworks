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
        :dwc_occurrence_id,
        :person_id,
        :taxon_name_id,
        :empty_rank,
        :otu_id,

        empty_rank: [],
        dwc_occurrence_id: [],
        otu_id: [],
        person_id: [],
        taxon_name_id: []
      ].inject([{}]){|ary, k| k.is_a?(Hash) ? ary.last.merge!(k) : ary.unshift(k); ary}.freeze

      # @param dwc_occurrence_id [Integer, Array, nil]
      #   the TW native id, *not* the occurrenceID
      attr_accessor :dwc_occurrence_id

      attr_accessor :otu_id
      attr_accessor :person_id
      attr_accessor :taxon_name_id

      # @return [Array]
      #   of labels of ranks in DwcOccurrence
      attr_accessor :empty_rank

      def initialize(query_params)
        super

        @dwc_occurrence_id = params[:dwc_occurrence_id]

        @otu_id = params[:otu_id]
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

      def otu_id
        [@otu_id].flatten.compact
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

      def person_id_facet
        return nil if person_id.empty?

        ::Queries.union(
          ::DwcOccurrence, [
            all_determined_by,
            all_georeferenced_by,
            all_collected_by,
            all_observed_by
          ])
      end

      def all_determined_by
        dwc_occurrences_from([::CollectionObject, ::FieldOccurrence], determiner_id: person_id)
      end

      def all_georeferenced_by
        dwc_occurrences_from([::CollectionObject, ::FieldOccurrence], georeferencer_id: person_id)
      end

      def all_collected_by
        dwc_occurrences_from([::CollectionObject], collector_id: person_id)
      end

      # FieldOccurrence collectors are observers.
      def all_observed_by
        dwc_occurrences_from([::FieldOccurrence], collector_id: person_id)
      end

      # @param klasses [Array] occurrence classes, each with a `Queries::<Class>::Filter`
      # @param filter_params [Hash] params for each of those filters, which
      #   also get this filter's project scope, including none (`project_id: false`)
      # @return [Scope]
      #   DwcOccurrences of the `klasses` records the filters match
      def dwc_occurrences_from(klasses, **filter_params)
        queries = klasses.map do |klass|
          q = "::Queries::#{klass.name}::Filter".constantize.new(
            filter_params.merge(project_id: project_id.presence || false)
          ).all

          ::DwcOccurrence.where(
            dwc_occurrence_object_type: klass.name,
            dwc_occurrence_object_id: q.select(:id)
          )
        end

        ::Queries.union(::DwcOccurrence, queries)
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

      def otu_id_facet
        return nil if otu_id.empty?

        queries = OCCURRENCE_SOURCES.map do |k|
          ::Queries::DwcOccurrence::Filter.new(
            "#{k}_query": {
              otu_id:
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
          otu_id_facet,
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
