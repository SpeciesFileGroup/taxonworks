# Helpers for queries that reference Identifier
#
# TODO: Some of this is only for autocomplete !!
# See anything refencing terms, query_string
#
# These queries are impacted by Shared::Containable.
# When Containable identifiers have to match, potentially
# targets directly, and indirectly through virtual containers.
#
module Queries::Concerns::Identifiers
  include Queries::Helpers

  extend ActiveSupport::Concern

  def self.params
    [
      :identifier,
      :identifier_end,
      :identifier_exact,
      :identifier_start,
      :identifier_type,
      :identifiers,
      :local_identifiers,
      :global_identifiers,
      :match_identifiers,
      :match_identifiers_caseless,
      :match_identifiers_delimiter,
      :match_identifiers_partial,
      :match_identifiers_type,
      :namespace_id,
      identifier_type: [],
    ]
  end

  included do
    # Matches on cached
    attr_accessor :identifier

    # @return param, nil (must be Integer or it silently fails)
    #  matches .identifier
    # @param identifier_end [Integer, nil]
    attr_accessor :identifier_end

    # Match like or exact on cached
    attr_accessor :identifier_exact

    # @return param, nil (must be Integer or it silently fails)
    # @param identifier_start [Integer, nil]
    #   matches .identifier
    attr_accessor :identifier_start

    # @param identifier_type [Array]
    #   of identifier types
    attr_accessor :identifier_type

    # @return [True, False, nil]
    #   true - has an identifier
    #   false - does not have an identifier
    #   nil - not applied
    attr_accessor :identifiers

    # @return [True, False, nil]
    #   true - has a local identifier
    #   false - does not have a local identifier
    #   nil - not applied
    attr_accessor :local_identifiers

    # @return [True, False, nil]
    #   true - has an global identifier
    #   false - does not have a global identifier
    #   nil - not applied
    attr_accessor :global_identifiers

    # @param match_identifiers_caseless [Boolean]
    # @return [Boolean, nil] default true
    #   if true then LOWER(cached) is matched to values.downcased
    #
    # !! Requires match_identifiers_delimiter to be present
    attr_accessor :match_identifiers_caseless

    # @param match_identifiers [String]
    # @return [String, nil]
    #   a list of delimited identifiers
    # !! Requires match_identifiers_delimiter to be present
    attr_accessor :match_identifiers

    # @param match_identifiers_delimiter [String]
    # A list delimiter, defaults to ','.  Is applied to `match_identifiers` to build an Array.
    #    Any reference is possible.
    # '\t' is translated to "\t"
    # '\n' is translated to "\n"
    attr_accessor :match_identifiers_delimiter

    # @param match_identifiers_partial [Boolean]
    # @return [Boolean, nil] default nil (exact)
    #   if true then each value matches any identifier whose cached
    #   contains it (wildcards both ends), e.g. 'ABC 12' matches 'ABC 123'.
    #   Only applies when match_identifiers_type is 'identifier'.
    attr_accessor :match_identifiers_partial

    # @return [String, nil]
    #  one of 'internal' or 'identifier'
    # if 'internal' then references the internal id of the object
    attr_accessor :match_identifiers_type

    # Limit to this namespace
    attr_accessor :namespace_id

    # Globally turn off (in crude manner) use of this concern.  Set in individual filters,
    # e.g. SqedDepictoin
    attr_accessor :no_identifier_clauses

    def identifier_start
      if @identifier_start.blank?
        nil
      else
        @identifier_start.to_s
      end
    end

    def identifier_end
      if @identifier_end.blank?
        nil
      else
        @identifier_end.to_s
      end
    end

    def match_identifiers_delimiter
      # '' would split the list into single characters
      return ',' if @match_identifiers_delimiter.nil? || @match_identifiers_delimiter == ''

      case @match_identifiers_delimiter
      when '\n', "\n"
        return "\n"
      when '\t', "\t"
        return "\t"
      else
        return @match_identifiers_delimiter
      end
    end

    def identifier_type
      [@identifier_type].flatten.compact.uniq
    end

    def match_identifiers_type
      @match_identifiers_type&.downcase
    end
  end

  def set_identifier_params(params)
    @global_identifiers = boolean_param(params, :global_identifiers)
    @identifier = params[:identifier]
    @identifier_end = integer_param(params, :identifier_end)
    @identifier_exact = boolean_param(params, :identifier_exact)
    @identifier_start = integer_param(params, :identifier_start)
    @identifier_type = params[:identifier_type]
    @identifiers = boolean_param(params, :identifiers)
    @local_identifiers = boolean_param(params, :local_identifiers)
    @match_identifiers = params[:match_identifiers]
    @match_identifiers_delimiter = params[:match_identifiers_delimiter]
    @match_identifiers_type = params[:match_identifiers_type]
    @match_identifiers_caseless = boolean_param(params, :match_identifiers_caseless)
    @match_identifiers_partial = boolean_param(params, :match_identifiers_partial)
    @namespace_id = params[:namespace_id]
  end

  # @return [Arel::Table]
  def identifier_table
    ::Identifier.arel_table
  end

  def self.merge_clauses
    [
      :global_identifiers_facet,
      :identifier_between_facet,
      :identifier_facet,
      :identifier_namespace_facet,
      :identifier_type_facet,
      :identifiers_facet,
      :local_identifiers_facet,
      :match_identifiers_facet,
    ]
  end

  def between
    Arel::Nodes::Between.new(
      identifier_table[:cached_numeric_identifier],
      Arel::Nodes::And.new(
        [ Arel::Nodes::SqlLiteral.new(identifier_start),
          Arel::Nodes::SqlLiteral.new(identifier_end) ]
      )
    )
  end

  # @return [Array]
  #   the list's non-blank values
  def match_identifiers_entries
    match_identifiers.strip.split(match_identifiers_delimiter).flatten.map(&:strip).reject(&:blank?).uniq
  end

  # @return [Array]
  #   the values that can be matched, see also `match_identifiers_entries`
  def identifiers_to_match
    ids = match_identifiers_entries
    if match_identifiers_type == 'internal'
      ids = ids.select{|i| i =~ /^\d+$/}
    end
    if match_identifiers_partial?
      ids = ids.select { |i| i.match?(MATCH_IDENTIFIERS_PARTIAL_MINIMUM) }
    end
    ids
  end

  # Partial matching ignores values the trigram index on `cached` can't
  # narrow down a search for: one such value slows the whole list to a scan
  # of the project's identifiers. The index needs 3 letters or digits in a
  # row, or 2 next to a separator within the value (e.g. 'AB_12', 'AB 12'),
  # so e.g. '12', 'a-1' and '%' are ignored. The facet warns about them, see
  # `FacetMatchIdentifiers.vue`.
  MATCH_IDENTIFIERS_PARTIAL_MINIMUM =
    /[[:alnum:]]{3}|[[:alnum:]]{2}[^[:alnum:]]|[^[:alnum:]][[:alnum:]]{2}/

  # Partial matching skips identifiers whose type matches this (LIKE)
  # pattern: a fragment of a UUID isn't a meaningful match, and leaving
  # UUIDs (over half of all identifiers) out keeps the trigram index on
  # `cached` small. Must stay in step with that index's WHERE clause.
  MATCH_IDENTIFIERS_PARTIAL_EXCLUDED_TYPES = 'Identifier::Global::Uuid%'.freeze

  # @return [Boolean]
  #   partial matching only applies to match_identifiers_type 'identifier'
  def match_identifiers_partial?
    match_identifiers_partial == true && match_identifiers_type == 'identifier'
  end

  # @return [Boolean]
  def match_identifiers_caseless?
    match_identifiers_caseless != false # nil or true
  end

  # @return [Array]
  #   the values that identifiers.cached is compared to:
  #   downcased when caseless, wrapped in wildcards when partial
  def match_identifiers_patterns
    ids = identifiers_to_match
    ids = ids.map(&:downcase) if match_identifiers_caseless?
    # Values are matched literally, `_` and `%` are not wildcards
    ids = ids.map { |i| "%#{ApplicationRecord.sanitize_sql_like(i)}%" } if match_identifiers_partial?
    ids
  end

  # @return [Arel::Nodes::Node]
  #   the identifiers.cached condition for match_identifiers_type 'identifier'
  def match_identifiers_cached_condition
    patterns = match_identifiers_patterns
    cached = identifier_table[:cached]

    condition =
      if match_identifiers_partial?
        # `NOT LIKE` rather than `NOT ILIKE`, as in the index's WHERE clause,
        # so the planner can use the index
        type_case_sensitive = true
        cached.matches_any(patterns, nil, !match_identifiers_caseless?)
          .and(identifier_table[:type].does_not_match(MATCH_IDENTIFIERS_PARTIAL_EXCLUDED_TYPES, nil, type_case_sensitive))
      elsif match_identifiers_caseless?
        Arel::Nodes::NamedFunction.new('LOWER', [cached]).in(patterns)
      else
        cached.in(patterns)
      end

    return condition if project_id.blank?

    # Limits the scan to the project's identifiers; the outer project
    # restriction is applied too late to help. Global identifiers on
    # community objects (e.g. ORCIDs) have no project.
    project = identifier_table[:project_id]
    condition.and(project.in([*project_id]).or(project.eq(nil)))
  end

  def match_identifiers_facet
    return nil if match_identifiers.blank?
    ids = identifiers_to_match

    if ids.empty?
      # Values that can't be matched (e.g. non-numeric internal ids, values
      # too short for partial matching) match nothing; a list of only blank
      # lines doesn't restrict
      return match_identifiers_entries.empty? ? nil : referenced_klass.none
    end

    a = nil

    case match_identifiers_type
    when 'internal'
      a = referenced_klass.where(id: ids)
    when 'identifier'
      a = referenced_klass.joins(:identifiers).where(match_identifiers_cached_condition).distinct
    when 'dwc_occurrence_id'
      a = referenced_klass.joins(:identifiers).where(identifiers: {cached: ids, type: 'Identifier::Global::Uuid::TaxonworksDwcOccurrence' }).distinct
    else
      return nil
    end

    a = referenced_klass_union([a, match_identifiers_container_match ]) if referenced_klass.is_containable?
    a
  end

  def identifiers_facet
    return nil if identifiers.nil?
    a = nil
    if identifiers
      a = referenced_klass.joins(:identifiers).distinct
    else
      a = referenced_klass.where.missing(:identifiers).distinct
    end

    if referenced_klass.is_containable?
      c = referenced_klass_union([a, identifiers_container_match ])
      @identifiers = !identifiers
      except = identifiers_container_match
      @identifiers = !identifiers

      return referenced_klass.from('(' + c.to_sql + " EXCEPT #{except.to_sql}) as #{table.name}")
    end

    a
  end

  def global_identifiers_facet
    return nil if global_identifiers.nil?
    a = nil

    if global_identifiers
      a = referenced_klass.joins(:identifiers).where("identifiers.type ILIKE 'Identifier::Global%'").distinct
    else
      i = ::Identifier.arel_table[:identifier_object_id].eq(table[:id]).and(
        ::Identifier.arel_table[:identifier_object_type].eq( table.name.classify.to_s )
      )
      a = referenced_klass.where.not(::Identifier::Local.where(i).arel.exists)
    end

    # TODO: this logic can almost certainly be simplified.  Test coverage is decent for attempts to do so.
    if referenced_klass.is_containable?
      c = referenced_klass_union([a, global_identifiers_container_match ].compact)

      @global_identifiers = !local_identifiers
      except = global_identifiers_container_match
      @global_identifiers = !local_identifiers

      if except
        return referenced_klass.from('(' + c.to_sql + " EXCEPT #{except.to_sql}) as #{table.name}")
      else
        return referenced_klass.from('(' + c.to_sql + ") as #{table.name}")
      end
    end

    a
  end

  def local_identifiers_facet
    return nil if local_identifiers.nil?
    a = nil

    if local_identifiers
      a = referenced_klass.joins(:identifiers).where("identifiers.type ILIKE 'Identifier::Local%'").distinct
    else
      i = ::Identifier.arel_table[:identifier_object_id].eq(table[:id]).and(
        ::Identifier.arel_table[:identifier_object_type].eq( table.name.classify.to_s )
      )
      a = referenced_klass.where.not(::Identifier::Local.where(i).arel.exists)
    end

    # TODO: this logic can almost certainly be simplified.  Test coverage is decent for attempts to do so.
    if referenced_klass.is_containable?
      c = referenced_klass_union([a, local_identifiers_container_match ].compact)

      @local_identifiers = !local_identifiers
      except = local_identifiers_container_match
      @local_identifiers = !local_identifiers

      if except
        return referenced_klass.from('(' + c.to_sql + " EXCEPT #{except.to_sql}) as #{table.name}")
      else
        return referenced_klass.from('(' + c.to_sql + ") as #{table.name}")
      end
    end

    a
  end

  # TODO: Simplify local/global copy-pasta
  def global_identifiers_facet
    return nil if global_identifiers.nil?
    a = nil

    if global_identifiers
      a = referenced_klass.joins(:identifiers).where("identifiers.type ILIKE 'Identifier::Global%'").distinct
    else
      i = ::Identifier.arel_table[:identifier_object_id].eq(table[:id]).and(
        ::Identifier.arel_table[:identifier_object_type].eq( table.name.classify.to_s )
      )
      a = referenced_klass.where.not(::Identifier::Global.where(i).arel.exists)
    end

    # TODO: this logic can almost certainly be simplified.  Test coverage is decent for attempts to do so.
    if referenced_klass.is_containable?
      c = referenced_klass_union([a, global_identifiers_container_match ].compact)

      @global_identifiers = !global_identifiers
      except = global_identifiers_container_match
      @global_identifiers = !global_identifiers

      if except
        return referenced_klass.from('(' + c.to_sql + " EXCEPT #{except.to_sql}) as #{table.name}")
      else
        return referenced_klass.from('(' + c.to_sql + ") as #{table.name}")
      end
    end

    a
  end

  def identifier_facet
    return nil if identifier.blank?

    q = referenced_klass.joins(:identifiers)

    w = identifier_exact ?
      identifier_table[:cached].eq(identifier) :
      identifier_table[:cached].matches('%' + identifier.to_s + '%')

    w = w.and(identifier_table[:namespace_id].eq(namespace_id)) if namespace_id
    a = q.where(w)

    a = referenced_klass_union([a, identifier_container_match]) if referenced_klass.is_containable?
    a
  end

  def identifier_type_facet
    return nil if identifier_type.empty?
    q = referenced_klass.joins(:identifiers)
    w = identifier_table[:type].in(identifier_type)
    a = q.where(w)

    a = referenced_klass_union([a, identifier_type_container_match ]) if referenced_klass.is_containable?
    a
  end

  def identifier_namespace_facet
    return nil if namespace_id.blank?
    q = referenced_klass.joins(:identifiers)
    a = q.where(identifier_table[:namespace_id].eq(namespace_id))

    a = referenced_klass_union([a, identifier_namespace_container_match ]) if referenced_klass.is_containable?
    a
  end

  def identifier_between_facet
    return nil if identifier_start.blank?
    @identifier_end = identifier_start if identifier_end.blank?

    w = between
    w = w.and(identifier_table[:namespace_id].eq(namespace_id)) if namespace_id # TODO: redundant with namespace facet likely

    a = referenced_klass.joins(:identifiers).where(w)
    a = referenced_klass_union([a, identifier_between_container_match]) if referenced_klass.is_containable?
    a
  end

  # @return [Arel::Nodes::Equality]
  def with_identifier_identifier
    identifier_table[:identifier].eq(query_string)
  end

  # @return [Arel::Nodes::Equality]
  def with_identifier_cached
    identifier_table[:cached].eq(query_string)
  end

  def with_identifier_wildcard_end
    identifier_table[:identifier].matches(end_wildcard)
  end

  # @return [Arel::Nodes::Equality]
  def with_identifier_cached_wildcard_end
    identifier_table[:cached].matches(end_wildcard)
  end

  # @return [Arel::Nodes::Equality]
  def with_identifier_cached_wildcarded
    identifier_table[:cached].matches(start_and_end_wildcard)
  end

  # !! We do not need identifier_cached_wildcarded

  # @return [Arel::Nodes::Grouping]
  def with_identifier_cached_like_fragments
    a = [ start_and_end_wildcard ]
    a = a + wildcard_wrapped_integers
    identifier_table[:cached].matches_any(a)
  end

  # TODO: make generic autcomplete include for all methods optimized

  # Autocomplete for tables *referencing* identifiers
  # See lib/queries/identifiers/autocomplete for autocomplete for identifiers
  #
  # May need to alter base query here
  #
  def autocomplete_identifier_cached_exact
    referenced_klass.joins(:identifiers).where(with_identifier_cached.to_sql)
  end

  def autocomplete_identifier_identifier_exact
    referenced_klass.joins(:identifiers).where(with_identifier_identifier.to_sql)
  end

  def autocomplete_identifier_cached_like
    referenced_klass.joins(:identifiers).where(with_identifier_cached_wildcarded.to_sql)
  end

  def autocomplete_identifier_matching_cached_anywhere
    referenced_klass.joins(:identifiers).where(with_identifier_cached_wildcarded.to_sql)
  end

  def autocomplete_identifier_matching_cached_fragments_anywhere
    referenced_klass.joins(:identifiers).where(with_identifier_cached_like_fragments.to_sql)
  end

  def match_identifier_order_by(target_query)
    case order_by
    when :match_identifiers
      if match_identifiers.present?

        ids = identifiers_to_match
        return target_query if ids.empty?

        case match_identifiers_type # rubocop:disable Metrics/BlockNesting
        when 'internal'
          o = "array_position(ARRAY[#{ids.join(',')}], #{table.name}.id)"
          target_query = target_query.order(Arel.sql(o))
        when 'identifier', 'dwc_occurrence_id'
          # Position of the first listed value each object's identifiers
          # match, one row per object.

          patterns = match_identifiers_patterns
            .collect { |i| ApplicationRecord.connection.quote(i) }.join(',')

          # As in match_identifiers_cached_condition
          if match_identifiers_partial?
            cached = 'sid.cached'
            comparison = match_identifiers_caseless? ? 'ILIKE' : 'LIKE'
          else
            cached = match_identifiers_caseless? ? 'LOWER(sid.cached)' : 'sid.cached'
            comparison = '='
          end

          # Only the identifiers of objects the filter matched are compared,
          # not every identifier of the type.
          i = ::Identifier
            .from('identifiers sid')
            .joins('JOIN matched_objects ON matched_objects.id = sid.identifier_object_id')
            .joins("JOIN unnest(ARRAY[#{patterns}]::text[]) WITH ORDINALITY AS p(pattern, position) ON #{cached} #{comparison} p.pattern")
            .where(sid: { identifier_object_type: referenced_klass.base_class.name })
            .group('sid.identifier_object_id')
            .select('sid.identifier_object_id, MIN(p.position) AS s')
          # As in match_identifiers_cached_condition
          if match_identifiers_partial?
            i = i.where.not('sid.type LIKE ?', MATCH_IDENTIFIERS_PARTIAL_EXCLUDED_TYPES)
          end

          target_query = referenced_klass
            .with(matched_objects: target_query.select("#{table.name}.id"), sid: i)
            .joins("JOIN sid on sid.identifier_object_id = #{table.name}.id")
            .order('sid.s', "#{table.name}.id") # id breaks ties so pages are stable
        end
      end
    end
    target_query
  end

  # def substring
  #   Arel::Nodes::NamedFunction.new('SUBSTRING', [ identifier_table[:identifier], Arel::Nodes::SqlLiteral.new("'([\\d]{1,9})$'") ]).as('integer')
  # end

end
