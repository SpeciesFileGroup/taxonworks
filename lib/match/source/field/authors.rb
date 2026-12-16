module Match
  module Source
    class Field

      # The authors: the first author's surname and initials, and every row
      # surname against every Source surname.
      class Authors < Field

        # Edit distances are reported up to this; anything larger is
        # reported as this.
        DISTANCE_CAP = 4

        # Max edits a match may allow: below the cap, whose value is
        # open-ended.
        MAX_EDITS = DISTANCE_CAP - 1

        # The first authors agree within this many edits, see #agrees?.
        AGREEING_DISTANCE = 1

        def compare(row, source)
          source_surnames = surnames(source)
          first_input = row.surnames.first
          first_source = source_surnames.first
          source_initials = first_author_initials(source)
          # row surname => [distance to each Source surname]
          distances = row.surnames.map { |s|
            source_surnames.map { |t| distance(s, t) }
          }

          {
            first_author_exact: (first_input && first_source) ?
              exact?(first_input, first_source) : nil,
            first_author_distance: distances.first&.first,
            author_distances: distances.map(&:min),
            # max edits => row authors paired with a Source author
            matched_author_counts: (0..MAX_EDITS).map { |edits|
              paired_count(distances, edits)
            },
            first_author_initials_match:
              initials_match(row.first_author_initials, source_initials),
            source_first_author_initials: source_initials,
            source_author_count: source_surnames.size
          }
        end

        # The first author is two thirds (half that with 1-2 edits), the share
        # of authors that agree a third.
        def score(c)
          s = 0.0
          s += 2 if c[:first_author_distance] == 0
          s += 1 if c[:first_author_distance]&.between?(1, 2)
          if c[:author_distances].any?
            s += c[:author_distances].count { |d| d&.zero? }.to_f /
              [c[:author_distances].size, c[:source_author_count]].max
          end
          s / 3.0
        end

        # The first author agrees, ignoring diacritics, case etc. (see
        # #distance) and up to AGREEING_DISTANCE edits (`Müler` / `Müller`).
        def agrees?(c)
          c[:first_author_distance].present? &&
            c[:first_author_distance] <= AGREEING_DISTANCE
        end

        # The first author, spelled as `author_matching` allows; with
        # `require_first_author_initials`, its initials (when both have some)
        # sharing a letter; and as `author_scope` asks, every row author
        # paired with a different Source author (see #paired_count), or both
        # having the same authors.
        def check(c, input, options)
          return [:none, { reason: :no_row_authors }] if input.surnames.empty?
          return [:fail, { reason: :no_source_authors }] if c[:source_author_count].to_i.zero?

          max_edits = options.author_matching == 'fuzzy' ? options.author_max_edits : 0
          first_author = c.slice(:first_author_exact, :first_author_distance)

          first_passes =
            if options.author_matching == 'exact'
              c[:first_author_exact]
            else
              c[:first_author_distance].to_i <= max_edits
            end

          return [:fail, { reason: :first_author_differs, **first_author }] unless first_passes

          # Same surname, different person: Smit, F.G.A.M. vs Smit, B.
          initials =
            if c[:first_author_initials_match] == false
              {
                row_initials: input.first_author_initials,
                source_initials: c[:source_first_author_initials]
              }
            end

          if initials && options.require_first_author_initials
            return [:fail, { reason: :initials_differ, **initials }]
          end

          counts = {
            matched_count: c[:matched_author_counts][max_edits],
            row_count: input.surnames.size,
            source_count: c[:source_author_count]
          }
          row_authors_found = counts[:matched_count] == counts[:row_count]
          all_match = row_authors_found && counts[:row_count] == counts[:source_count]

          if (options.author_scope == 'row' && !row_authors_found) ||
              (options.author_scope == 'all' && !all_match)
            return [:fail, { reason: :authors_not_found, **counts }]
          end

          [
            all_match && c[:first_author_exact] && initials.nil? ? :pass : :differs,
            { reason: :compared, **first_author, **counts, initials_differ: !initials.nil?, **initials.to_h }
          ]
        end

        private

        # Whether two surnames are spelled identically, ignoring particles.
        # A Source's surnames (`cached_author_string`) leave its particles
        # out. Its citation keeps them, and so does a row copied from it:
        # `di Caporiacco` against `Caporiacco`. A particle may also be
        # capitalized (`Den Bieman`).
        def exact?(a, b)
          ::Utilities::AuthorNames.surname_words(a) ==
            ::Utilities::AuthorNames.surname_words(b)
        end

        # Edit distance between two surnames, ignoring diacritics, case,
        # spaces, and punctuation (`Müller` = `Muller`, `De Long` = `DeLong`;
        # see #keys): the smallest distance between any key of `a` and any key
        # of `b`, capped at DISTANCE_CAP.
        def distance(a, b)
          @distances ||= {}
          @distances[[a, b]] ||= keys(a).product(keys(b)).map { |x, y|
            if x == y
              0
            elsif (x.length - y.length).abs >= DISTANCE_CAP
              DISTANCE_CAP
            else
              [DidYouMean::Levenshtein.distance(x, y), DISTANCE_CAP].min
            end
          }.min
        end

        # The whole name and each of its words, particles aside: one side may
        # cite only part of a compound surname (`García López` as `García`,
        # `Gomes Alves` as `Alves`, `van der Merwe` as `Merwe`).
        def keys(name)
          @keys ||= {}
          @keys[name] ||=
            [name, *::Utilities::AuthorNames.surname_words(name)]
              .map { |n| ::Utilities::AuthorNames.fold(n) }
              .reject(&:empty?).uniq
        end

        def surnames(source)
          @surnames ||= {}
          @surnames[source.id] ||=
            ::Utilities::AuthorNames.surnames(source.cached_author_string)
        end

        # A Source's `author` is BibTeX ("Last, Given and Last, Given").
        # `BibTeX::Names.parse` gives the list of names (nil if it can't
        # parse); its `.first` is the first author (a BibTeX::Name), whose
        # `.first` is that author's given names, e.g. "Franciscus Gerardus
        # Albertus Maria" from "Smit, Franciscus Gerardus Albertus Maria and
        # Jones, A."; nil when there are none ("Smit").
        def first_author_initials(source)
          @initials ||= {}
          @initials[source.id] ||= ::Utilities::AuthorNames.initials(
            BibTeX::Names.parse(source.author.to_s)&.first&.first
          )
        end

        # How many row authors can each be paired with a different Source
        # author, within max_edits: `Emery, Emery & Popple` finds 2 in `Emery,
        # Popple & Smith`, not 3. As many as possible, see
        # Utilities::BipartiteMatching: with 1 edit, row `Smith, Smyth` against
        # Source `Smyth, Smit` pairs Smith-Smit so that Smyth gets Smyth.
        #
        # @param distances [Array<Array>] per row author, the distance to each
        #   Source author
        # @return [Integer]
        def paired_count(distances, max_edits)
          # per row author, the Source authors within max_edits
          candidates = distances.map { |to_source_authors|
            to_source_authors.each_with_index.filter_map { |d, source_author|
              source_author if d && d <= max_edits
            }
          }

          ::Utilities::BipartiteMatching.maximum(candidates).size
        end

        # Lenient on purpose: people go by a later given name (Jordan, K. is
        # Heinrich Ernst Karl), and lists get middle initials wrong (Amarga,
        # A.C. is Ace Kevin S.); only initials with nothing in common
        # disagree.
        #
        # @return [Boolean, nil] nil when either has no initials, otherwise
        #   whether they share an initial
        def initials_match(a, b)
          return nil if a.empty? || b.empty?

          a.intersect?(b)
        end

      end
    end
  end
end
