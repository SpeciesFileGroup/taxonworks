module Match
  module Source

    # The thresholds a candidate has to meet to pass (Match::Source::Evaluation
    # applies them). There are no defaults here: each caller brings its own
    # complete set, so changing one caller's choices can't change another's.
    # The API's is API_PRESET; the Match sources task owns its own
    # (`defaultOptions()`, which the user can change) and applies it in the
    # browser.
    #
    # Usage:
    #   Match::Source::Options.api
    class Options

      AUTHOR_SCOPES = [
        'first', # the row's first author is the Source's first author
        'row', # ... and every other author in the row is in the Source
        'all' # ... and the Source has no others
      ].freeze

      AUTHOR_MATCHINGS = [
        'exact', # surnames spelled identically, particles aside
        'folded', # ignoring diacritics and case, see Field::Authors#distance
        'fuzzy' # ... and up to `author_max_edits` misspellings
      ].freeze

      # As Candidates' default year_window: candidates aren't gathered from
      # further than that.
      MAX_YEAR_TOLERANCE = 2

      # What GET /api/v1/sources/match judges with. Part of the API's
      # contract: change it deliberately, not to follow the task's preset.
      API_PRESET = {
        prefer_project_sources: true,
        year_tolerance: 0,
        match_year_suffix: false,
        author_scope: 'row',
        author_matching: 'fuzzy',
        author_max_edits: 1,
        require_first_author_initials: true,
        min_title_similarity: 0.6,
        min_journal_similarity: 0.0,
        require_volume: true,
        require_page: true,
        # A candidate passes only when it's also `corroborated` (see
        # Candidates::CORROBORATING_ALONE): agreeing on one weak field, a
        # surname alone, isn't a match. The Match sources task doesn't
        # require it: a curator sees each candidate's checks and decides.
        require_corroboration: true
      }.freeze

      KEYS = API_PRESET.keys.freeze

      attr_reader(*KEYS)

      def self.api
        new(**API_PRESET)
      end

      # @param options every one of KEYS; numbers out of range are clamped
      # @raise [ArgumentError] for a missing or unknown option, or an unknown
      #   author_scope or author_matching
      def initialize(**options)
        missing = KEYS - options.keys
        unknown = options.keys - KEYS
        raise ArgumentError, "missing options: #{missing.join(', ')}" if missing.any?
        raise ArgumentError, "unknown options: #{unknown.join(', ')}" if unknown.any?

        options.each { |key, value| instance_variable_set("@#{key}", value) }

        unless AUTHOR_SCOPES.include?(author_scope)
          raise ArgumentError, "unknown author_scope: #{author_scope}"
        end
        unless AUTHOR_MATCHINGS.include?(author_matching)
          raise ArgumentError, "unknown author_matching: #{author_matching}"
        end

        @year_tolerance = year_tolerance.clamp(0, MAX_YEAR_TOLERANCE)
        @author_max_edits = author_max_edits.clamp(1, Field::Authors::MAX_EDITS)
        @min_title_similarity = min_title_similarity.to_f.clamp(0.0, 1.0)
        @min_journal_similarity = min_journal_similarity.to_f.clamp(0.0, 1.0)
      end

      def to_h
        KEYS.index_with { |key| public_send(key) }
      end

    end
  end
end
