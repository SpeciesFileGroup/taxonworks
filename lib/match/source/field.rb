module Match
  module Source

    # One field of a citation (year, authors, title, ...) and everything
    # Match::Source::Candidates knows about comparing it: how a row's value
    # compares to a Source's, and how much an agreement counts when ordering
    # candidates.
    #
    # Subclasses implement #compare, #score, #agrees? and #check; #prepare
    # is for a field that needs more than the Source's own columns (e.g. its
    # DOIs), or that compares in the database (Utilities::Rails::Trigrams),
    # done once for all candidates.
    #
    # A field instance lives for one Candidates#call, so it may memoize.
    #
    # #check judges a comparison under a caller's Match::Source::Options, for
    # Match::Source::Evaluation, and returns facts (data) about it. Facts and
    # options are worded in the Match sources task
    # (app/javascript/vue/tasks/sources/match/utils/facts.js and
    # requirements.js), which keeps in step with #check. A check is one of:
    #   :pass - agrees
    #   :differs - disagrees, but the options don't require it to agree
    #   :fail - disagrees, and the options require it to agree
    #   :none - not compared, missing from the row or the Source
    class Field

      # Trigram similarity is noisy for short strings, so a similarity at or
      # above this reads as agreeing even when no minimum is required.
      SIMILAR = 0.8

      # @return [Symbol] the field's name, e.g. :page
      def self.key
        name.demodulize.underscore.to_sym
      end

      # @param candidates [Hash] Match::Source::InputRow => [Source, ...], each
      #   row's gathered candidates
      def prepare(candidates); end

      # @param row [Match::Source::InputRow]
      # @param source [Source]
      # @return [Hash] this field's comparison keys, nil values when either
      #   side is missing
      def compare(row, source)
        raise NotImplementedError
      end

      # How well this field agrees, for ordering candidates; how much that
      # counts against the other fields is Candidates::FIELD_WEIGHTS.
      # @param comparison [Hash] a candidate's merged comparisons
      # @return [Float] 0 (no agreement, or not compared) .. 1 (full agreement)
      def score(comparison)
        raise NotImplementedError
      end

      # Whether this field agrees outright, e.g. the same year, a similar
      # title; see Candidates::CORROBORATING_ALONE.
      # @param comparison [Hash] a candidate's merged comparisons
      # @return [Boolean] false when not compared
      def agrees?(comparison)
        raise NotImplementedError
      end

      # How this field of a candidate compares under the options.
      # @param comparison [Hash] a candidate's merged comparisons
      # @param input [Match::Source::InputRow] the candidate's row
      # @param options [Match::Source::Options]
      # @return [Array] [check, facts]: the check a Symbol (see above); facts
      #   a Hash of what was found, `reason:` (a Symbol) and the values it
      #   needs, e.g. `{ reason: :years_differ, difference: 2 }`
      def check(comparison, input, options)
        raise NotImplementedError
      end

      private

      # @param minimum [Float] 0 when not required
      def similarity_check(similarity, minimum)
        return [:none, { reason: :not_compared }] if similarity.nil?

        facts = { reason: :similarity, similarity: }

        if minimum > 0 && similarity < minimum
          [:fail, facts]
        elsif similarity >= SIMILAR || (minimum > 0 && similarity >= minimum)
          [:pass, facts]
        else
          [:differs, facts]
        end
      end

      # @param match [Boolean, nil] nil when not compared
      def equality_check(match, required)
        if match.nil?
          [:none, { reason: :not_compared }]
        elsif match
          [:pass, { reason: :same }]
        else
          [required ? :fail : :differs, { reason: :differs }]
        end
      end

    end
  end
end
