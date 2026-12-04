module Match
  module Source

    # Judges one row of Match::Source::Candidates#call under a caller's
    # Match::Source::Options (today the API's preset; the Match sources task
    # judges in the browser, see SourcesController#match): how each
    # candidate's fields compare (Field#check), which candidates pass, whether
    # the row is matched, and which candidates are worth listing.
    #
    # Usage:
    #   result = Match::Source::Candidates.new(...).call.first
    #   e = Match::Source::Evaluation.new(result, Match::Source::Options.api)
    #   e.status # => :matched
    #   e.match # => the matched candidate (a Candidates candidate Hash)
    class Evaluation

      # The fields checked, in the order they're reported.
      FIELDS = [
        Field::Doi, Field::Year, Field::Authors, Field::Title, Field::Journal,
        Field::Volume, Field::Page
      ].freeze

      attr_reader :input, :candidates, :options

      # @return [Integer] the row's index, as Candidates#call
      attr_reader :result_index

      # @param result [Hash] one row of Match::Source::Candidates#call
      # @param options [Match::Source::Options]
      def initialize(result, options)
        @result_index = result[:index]
        @input = result[:input]
        @candidates = result[:candidates]
        @options = options
        @fields = FIELDS.map(&:new)
      end

      # @return [Symbol]
      #   :empty - the row has nothing to match on
      #   :matched - see #match
      #   :ambiguous - several candidates pass, none stands out
      #   :unmatched - none do
      def status
        return :empty if input.empty?
        return :matched if match

        passing.any? ? :ambiguous : :unmatched
      end

      # @return [Hash, nil] the candidate the row matches: the only one with
      #   the row's DOI; otherwise the only one that passes; otherwise, of
      #   several that pass and with `prefer_project_sources`, the only one
      #   in the project
      def match
        return @match if defined?(@match)

        in_project = passing.select { |c| c[:in_project] }

        @match =
          if by_doi.one?
            by_doi.first
          elsif passing.one?
            passing.first
          elsif options.prefer_project_sources && in_project.one?
            in_project.first
          end
      end

      # @param candidate [Hash] one of #candidates
      # @return [Hash]
      #   checks: { field key => check (see Field) }
      #   facts: { field key => Hash, see Field#check }
      #   passes: Boolean
      def evaluation_of(candidate)
        evaluations[candidate]
      end

      # A candidate passes when no field fails (and, under
      # require_corroboration, it is `corroborated`), or when it has the
      # row's DOI, which wins over everything else.
      def passes?(candidate)
        evaluation_of(candidate)[:passes]
      end

      # @return [Array<Hash>] the candidates worth showing, best first, the
      #   match before them: those that pass; when none do, those that are
      #   `corroborated` (see Candidates::CORROBORATING_ALONE)
      def listed
        @listed ||= begin
          shown = passing.any? ? passing : candidates.select { |c| c[:corroborated] }
          match ? [match] + (shown - [match]) : shown
        end
      end

      private

      # candidate => evaluation; by identity, two candidates may compare
      # equal.
      def evaluations
        @evaluations ||= candidates.each_with_object({}.compare_by_identity) { |c, h|
          checks = {}
          facts = {}
          @fields.each do |f|
            checks[f.class.key], facts[f.class.key] = f.check(c, input, options)
          end

          h[c] = {
            checks:,
            facts:,
            passes: checks[:doi] == :pass || (
              checks.values.none?(:fail) &&
                (!options.require_corroboration || c[:corroborated])
            )
          }
        }
      end

      def by_doi
        @by_doi ||= candidates.select { |c| evaluation_of(c)[:checks][:doi] == :pass }
      end

      def passing
        @passing ||= candidates.select { |c| passes?(c) }
      end

    end
  end
end
