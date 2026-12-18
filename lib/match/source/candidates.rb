# Gathers candidate Sources for rows of citation data and compares each
# candidate to its row field by field.
#
# No decision is made here as to which candidate (if any) *is* the match -
# each candidate carries per-field comparisons (year difference, author edit
# distances, title similarity, ...), and Match::Source::Evaluation judges
# them under the caller's options (Match::Source::Options).
# `corroborated` doesn't depend on options; it decides which candidates are
# listed when none pass.
#
# Candidates are found by Match::Source::Gather (SQL), then compared in Ruby
# by each Match::Source::Field in FIELD_WEIGHTS, and ordered by the fields'
# weighted agreement. With a restrict_to of COMPARE_ALL_LIMIT or fewer
# Sources, those gathering doesn't find are considered too, kept when
# `corroborated`.
#
# Usage:
#   Match::Source::Candidates.new(
#     rows: [{ authors: 'Ritzi, C.M. & J.O. Whitaker', year: '2003' }],
#     project_id: 1
#   ).call
#
# Returns an Array with one Hash per row:
#   [
#     {
#       index: 0,
#       input: <Match::Source::InputRow>, # the row as parsed
#       candidates: [
#         {
#           source: <Source>,
#           in_project: true,
#           project_source_id: 12, # nil when not in the project
#           year_difference: 0, # nil when either year is missing
#           year_suffix_match: nil, # nil when either suffix is missing
#           first_author_exact: true, # identical as written
#           first_author_distance: 0, # edit distance, diacritics/case
#             # folded, capped at Field::Authors::DISTANCE_CAP
#           author_distances: [0, 0], # per row surname, closest Source author
#           matched_author_counts: [2, 2, 2, 2], # row authors paired with
#             # a Source author, per max edits 0..Field::Authors::MAX_EDITS
#           first_author_initials_match: true, # nil when either has none;
#             # false when they share no initial (F.G.A.M. vs B.)
#           source_first_author_initials: ['C', 'M'],
#           source_author_count: 2,
#           title_similarity: 0.93, # 0..1 trigram similarity, or for a
#             # verbatim row the share of the title found in it
#           journal_similarity: 0.61,
#           volume_match: true,
#           page_match: true, # the first page, or within the range
#           title_required: true, # see #title_required?
#           doi_match: nil,
#           corroborated: true # enough fields agree to list the candidate
#             # when none pass, see CORROBORATING_ALONE
#         }, ...
#       ]
#     }, ...
#   ]
#
# Claude (Anthropic) provided > 50% of the code for this class.
module Match
  module Source
    class Candidates

      # Max candidates returned per row.
      CANDIDATES_LIMIT = 15

      # When restrict_to has this many Sources or fewer, every one is
      # compared to every row instead of being gathered: a curator who picked
      # a few Sources expects each to be considered, whatever Gather's
      # thresholds would have let through. Those not gathered are kept only
      # when `corroborated` (a row of only `1990` gets none of them).
      COMPARE_ALL_LIMIT = 50

      # Row keys accepted, as Match::Source::InputRow#initialize.
      INPUT_KEYS = %i{authors year title journal volume pages doi verbatim}.freeze

      # The fields compared, and how much each one's agreement (0..1, see
      # Field#score) counts when ordering candidates. A shared DOI outweighs
      # most other agreement. The title counts a little more than the journal:
      # an author's works of a year are often in the same journal, rarely
      # under similar titles.
      #
      # The weights only order candidates: which CANDIDATES_LIMIT are kept,
      # the order they're listed in, and so an ambiguous row's best guess.
      # Whether a row is matched comes from Match::Source::Evaluation, which
      # doesn't use them. Measured once (Nov. 2026, not
      # yet a repeatable task): 2,000 random Sources, each matched from its
      # own rendered citation; title 1.25 instead of 1.0 changed no outcome
      # under the options the task and API then defaulted to (now
      # Match::Source::Options::API_PRESET). Measure again before changing
      # them.
      FIELD_WEIGHTS = {
        Field::Doi => 4.0,
        Field::Year => 1.5,
        Field::Authors => 1.5,
        Field::Title => 1.25,
        Field::Journal => 1.0,
        Field::Volume => 1.0,
        Field::Page => 1.0
      }.freeze

      # A candidate is `corroborated` when one of these fields agrees (see
      # Field#agrees?): each is strong evidence on its own.
      CORROBORATING_ALONE = [Field::Doi, Field::Title].freeze

      # ... or when CORROBORATING_COUNT of these agree: each is weak evidence
      # on its own. The year is shared by an author's works of a year, and the
      # journal by many of them; a volume or page may agree by chance
      # (`1`). The authors count, but never alone: most candidates are
      # gathered by the row's first surname (see Match::Source::Gather), so
      # their first author agreeing is expected; with one more field it tells
      # a candidate apart from the author's other works.
      CORROBORATING_TOGETHER = [
        Field::Authors, Field::Year, Field::Journal, Field::Volume,
        Field::Page
      ].freeze

      CORROBORATING_COUNT = 2

      attr_reader :rows, :project_id, :limit_to_project, :year_window,
        :restrict_to

      # @param rows [Array<Hash>] keys as Match::Source::InputRow#initialize
      # @param limit_to_project [Boolean] only Sources in the project
      # @param year_window [Integer] gather Sources up to this many years
      #   either side of the row's year
      # @param restrict_to [ActiveRecord::Relation, nil] only these Sources,
      #   e.g. a Queries::Source::Filter's; a relation of Source (as
      #   Queries::Query::Autocomplete#restrict_to), any select on it is
      #   replaced with `select(:id)`. nil (default) is no restriction.
      def initialize(
        rows:, project_id:, limit_to_project: false, year_window: 2,
        restrict_to: nil
      )
        if !restrict_to.nil? &&
            !(restrict_to.is_a?(ActiveRecord::Relation) &&
              restrict_to.klass <= ::Source)
          raise ArgumentError, 'restrict_to must be a relation of Source'
        end

        @rows = rows.map { |r| InputRow.new(**r.to_h.symbolize_keys.slice(*INPUT_KEYS)) }
        @project_id = project_id
        @limit_to_project = limit_to_project
        @year_window = year_window.to_i
        @restrict_to = restrict_to
      end

      def call
        gathered = Gather.new(indexed_rows:, restriction:, year_window:).call
        compared_all = compare_all
        ids_by_row =
          if compared_all
            compared_all.to_h { |i, ids| [i, (gathered[i] || []) | ids] }
          else
            gathered
          end

        all_ids = ids_by_row.values.flatten.uniq
        sources = ::Source
          .where(id: all_ids)
          .index_by(&:id)
        # source id => its ProjectSource's id
        project_sources = ::ProjectSource
          .where(project_id:, source_id: all_ids)
          .pluck(:source_id, :id)
          .to_h

        # row => [Source, ...]
        sources_by_row = rows.each_with_index.to_h { |row, index|
          [row, (ids_by_row[index] || []).filter_map { |id| sources[id] }]
        }

        weights = FIELD_WEIGHTS.to_h { |klass, weight| [klass.new, weight] }
        fields = weights.keys
        fields.each { |f| f.prepare(sources_by_row) }
        alone = fields.select { |f| CORROBORATING_ALONE.include?(f.class) }
        together = fields.select { |f|
          CORROBORATING_TOGETHER.include?(f.class)
        }

        rows.each_with_index.map do |row, index|
          candidates = sources_by_row[row].map { |source|
            c = compare(row, source, fields)
            c[:title_required] = title_required?(row, c)
            c.merge(
              in_project: project_sources.key?(source.id),
              project_source_id: project_sources[source.id],
              corroborated: alone.any? { |f| f.agrees?(c) } ||
                together.count { |f| f.agrees?(c) } >= CORROBORATING_COUNT
            )
          }

          {
            index:,
            input: row,
            candidates: candidates
              .select { |c|
                compared_all.nil? || c[:corroborated] ||
                  gathered[index]&.include?(c[:source].id)
              }
              .sort_by { |c|
                score = weights.sum { |f, weight| weight * f.score(c) }
                [-score, c[:source].id]
              }
              .first(CANDIDATES_LIMIT)
          }
        end
      end

      private

      # A verbatim citation's title isn't told apart from its journal (see
      # InputRow#unparsed_text), so one written without a title (`Author
      # year. Journal vol: page`, as in catalogs) has only the journal to
      # compare with the Source's title. When the volume and page agree,
      # they place the work, and the title isn't required; it still counts
      # when it agrees. Required when given as a field.
      def title_required?(row, comparison)
        !row.title.nil? ||
          !(comparison[:volume_match] && comparison[:page_match])
      end

      def indexed_rows
        rows.each_with_index.map { |r, i| [i, r] }.reject { |_, r| r.empty? }
      end

      # @return [ActiveRecord::Relation, nil] the Sources considered, of
      #   restrict_to and limit_to_project; nil when all of them are
      def restriction
        return @restriction if defined?(@restriction)

        scopes = []
        scopes << restrict_to.unscope(:order).reselect(:id) if restrict_to
        if limit_to_project
          scopes << ::ProjectSource.where(project_id:).select(:source_id)
        end

        @restriction =
          scopes.inject(nil) { |q, scope| (q || ::Source).where(id: scope) }
      end

      # @return [Hash, nil] as Gather#call, every Source of restrict_to (in
      #   the project, with limit_to_project) for every non-empty row; nil
      #   without restrict_to, or when it has more than COMPARE_ALL_LIMIT
      def compare_all
        return nil if restrict_to.nil?

        ids = restriction.limit(COMPARE_ALL_LIMIT + 1).pluck(:id)
        return nil if ids.size > COMPARE_ALL_LIMIT

        indexed_rows.to_h { |i, _| [i, ids] }
      end

      def compare(row, source, fields)
        fields.each_with_object({ source: }) { |f, h|
          h.merge!(f.compare(row, source))
        }
      end

    end
  end
end
