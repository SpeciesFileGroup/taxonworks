module Match
  module Source

    # Finds the Sources worth comparing to each row, out of every Source, so
    # the choice is made in the database: one query per strategy, for all the
    # rows it applies to.
    #
    # Strategies, in order:
    # - DOI: every Source with the row's DOI
    # - surname and year, or surname alone when the row has no year: the
    #   row's best GATHER_LIMIT
    # - whole text, only for rows nothing was found for yet: Sources with the
    #   row's key words (see #key_words) in `cached`, and those with its
    #   title's (see #title_key_words), the row's best GATHER_LIMIT of each.
    #   A text without key words (a journal name, a few common words) can't
    #   single out a work, and isn't looked up.
    # A row goes through at most one of the limited strategies, so it gets at
    # most GATHER_LIMIT Sources (twice that by whole text) plus its DOI's.
    #
    # The SQL ranking (ORDER BY in #lateral) only decides which Sources are
    # kept; it deliberately repeats a rough version of some field comparisons
    # so that the row's own Source isn't crowded out by a common surname's
    # other works. What a field comparison *means* is in Match::Source::Field
    # and its subclasses, in Ruby, on what's gathered here.
    class Gather

      # Sources gathered per row by a surname or whole-text strategy.
      GATHER_LIMIT = 40

      # Low enough to gather misspelled and diacritic-variant surnames
      # (`Mueller` / `Müller` is ~0.5); the year window keeps the candidate
      # set small.
      AUTHOR_WORD_SIMILARITY_THRESHOLD = 0.4

      # How alike a key word and a word of a Source's `cached` must be: a
      # misspelling or a diacritic apart, not a different word.
      KEY_WORD_SIMILARITY_THRESHOLD = 0.6

      # The row's longest words, at least KEY_WORD_MIN_LENGTH letters, are its
      # key words (see #key_words); KEY_WORDS of them, all required.
      KEY_WORDS = 2
      KEY_WORD_MIN_LENGTH = 5

      # Words too common in titles and journal names to pick out a work.
      COMMON_WORDS = %w{
        the and for with from into des der die das und von les une sur del
        los las della delle dans avec nach sowie neue nouvelle nuevo nuevos
        zur zum ueber über pour par est not new notes note species genus
        description descriptions some part revision catalogue journal
        bulletin annales proceedings transactions society société
        entomological entomologique zoological zoologische entomologische
        zeitschrift review records
      }.to_set.freeze

      # Each gathering query's statement_timeout: a safeguard against an
      # unexpectedly slow query plan, well above what a request takes.
      STATEMENT_TIMEOUT_MS = 60_000

      # How well Source `m` agrees with `input_row`, each term 0..1, for
      # #lateral's ORDER BY (see there).
      SCORE_SQL = <<~SQL.freeze
        -- add up column matching scores against multiple columns:
        (CASE WHEN m.year = input_row.year THEN 1 ELSE 0 END)
        + COALESCE(GREATEST(
          word_similarity(input_row.first_word, m.cached_author_string),
          word_similarity(input_row.last_word, m.cached_author_string)
        ), 0)
        -- the first author; cached_author_string is `A`, `A & B`,
        -- or `A, B & C`
        + (CASE WHEN lower(split_part(
            split_part(m.cached_author_string, ',', 1), ' & ', 1
          )) = lower(input_row.first_surname) THEN 1 ELSE 0 END)
        + (CASE WHEN input_row.journal IS NULL THEN 0 ELSE
          COALESCE(GREATEST(
            similarity(input_row.journal, m.journal),
            similarity(
              input_row.journal,
              (SELECT ser.name FROM serials ser WHERE ser.id = m.serial_id)
            ),
            similarity(input_row.journal, m.booktitle)
          ), 0)
        END)
        -- the volume number, as Utilities::Bibliography.volume_number
        + (CASE WHEN lower(substring(
            regexp_replace(trim(m.volume), '^vol(ume)?\\.?\\s*', '', 'i')
            from '^[^\\s(:,;]+'
          )) = input_row.volume THEN 1 ELSE 0 END)
        + (CASE WHEN substring(m.pages from '\\d+') = input_row.first_page
          THEN 1 ELSE 0 END)
        + COALESCE(similarity(input_row.title, m.title), 0)
        + COALESCE(word_similarity(m.title, input_row.unparsed_text), 0)
      SQL

      attr_reader :indexed_rows, :restriction, :year_window

      # @param indexed_rows [Array] [[row index, Match::Source::InputRow], ...]
      #   non-empty rows only
      # @param restriction [ActiveRecord::Relation, nil] only gather these
      #   Sources, nil for any (see Candidates#restriction)
      def initialize(indexed_rows:, restriction:, year_window:)
        @indexed_rows = indexed_rows
        @restriction = restriction
        @year_window = year_window
      end

      # @return [Hash] row index => [source_id, ...]
      # @raise [ActiveRecord::QueryCanceled] when a query runs past its
      #   statement_timeout
      def call
        result = Hash.new { |h, k| h[k] = [] }
        return result if indexed_rows.empty?

        ::Source.transaction do
          ::Source.connection.execute(
            "SET LOCAL statement_timeout = #{STATEMENT_TIMEOUT_MS}"
          )
          ::Source.connection.execute(
            'SET LOCAL pg_trgm.word_similarity_threshold = ' \
              "#{AUTHOR_WORD_SIMILARITY_THRESHOLD}"
          )

          by_doi(result)

          with_year = indexed_rows.select { |_, r| r.surnames.any? && r.year }
          lateral(result, with_year, surname_condition(with_year: true))

          without_year = indexed_rows.select { |_, r|
            r.surnames.any? && r.year.nil?
          }
          lateral(result, without_year, surname_condition(with_year: false))

          # Rows nothing was found for yet (no DOI, no surname match): look
          # for their whole text in each Source's `cached`.
          by_text = indexed_rows.select { |i, r|
            result[i].empty? && (r.unparsed_text || r.title)
          }
          ::Source.connection.execute(
            'SET LOCAL pg_trgm.word_similarity_threshold = ' \
              "#{KEY_WORD_SIMILARITY_THRESHOLD}"
          )
          by_key_words(result, by_text) { |r| key_words(r) }

          # The key words may be the journal's, which the Source may write
          # differently (abbreviated, another name), and find other works:
          # look by the title's too, the text before the first sentence break.
          by_title = by_text.select { |_, r|
            title_key_words(r).any? && title_key_words(r) != key_words(r)
          }
          by_key_words(result, by_title) { |r| title_key_words(r) }
        end

        result.transform_values(&:uniq)
      end

      private

      # The row's distinctive words, to look for its whole text by: a whole
      # citation shares common trigrams with most Sources, so it can't be
      # looked up selectively, but its longest uncommon words can (the
      # trigram index on `cached`, as #surname_condition). URLs aren't read.
      # @return [Array<String>] at most KEY_WORDS, longest first
      def key_words(row)
        @key_words ||= {}
        @key_words[row] ||= key_words_of([row.title, row.unparsed_text].compact.join(' '))
      end

      # @param text [String, nil]
      # @return [Array<String>] see #key_words
      def key_words_of(text)
        text.to_s
          .gsub(%r{\b(?:https?://|www\.)\S+}i, ' ')
          .downcase.scan(/[[:alpha:]]+/)
          .reject { |w| w.length < KEY_WORD_MIN_LENGTH || COMMON_WORDS.include?(w) }
          .uniq.each_with_index.sort_by { |w, i| [-w.length, i] }
          .map(&:first).first(KEY_WORDS)
      end

      # Gathers each row by the key words the block gives for it.
      # @param indexed [Array] [[row index, InputRow], ...]
      def by_key_words(result, indexed, &keys)
        indexed.group_by { |_, r| keys.call(r).size }.each do |n, rows|
          lateral(result, rows, key_words_condition(n), keys:) if n > 0
        end
      end

      # The key words of the row's title: its title field, or the text of a
      # verbatim citation before the first sentence break.
      # @return [Array<String>] see #key_words
      def title_key_words(row)
        @title_key_words ||= {}
        @title_key_words[row] ||=
          key_words_of(row.title || row.unparsed_text.to_s.split(/\.\s/, 2).first)
      end

      # @param n [Integer] how many key words the rows have
      # @return [String] SQL for #lateral: `cached` has each of them
      def key_words_condition(n)
        (1..n).map { |k| "input_row.key#{k} <% s.cached" }.join(' AND ')
      end

      def by_doi(result)
        with_doi = indexed_rows.select { |_, r| r.doi }
        return if with_doi.empty?

        scope = Field::Doi.identifiers
        if restriction
          scope = scope.where(identifier_object_id: restriction.select(:id))
        end

        # A DOI should be on at most one Source, but the uniqueness validation
        # misses case variants (`10.1007/BF02372110` vs `10.1007/bf02372110`)
        # and some exact duplicates exist anyway; gather them all, so the row
        # shows as ambiguous.
        # TODO: remove the several-Sources handling here (and the 'a DOI on
        # several Sources' spec) once the Identifier::Global DOI validation is
        # case-insensitive and the existing duplicates are resolved.
        found = Field::Doi.source_ids_by_doi(
          with_doi.map { |_, r| r.doi }.uniq, scope
        )

        with_doi.each do |i, r|
          result[i].concat(found[r.doi]) if found.key?(r.doi)
        end
      end

      # The row's first surname is in the Source's authors, and its year within
      # year_window when it has one. Either the surname's first or last word
      # will do, since one side may cite only part of a compound surname
      # (`García López` as `García`, `Gomes Alves` as `Alves`); a particle is
      # never a surname's word (`van der Merwe`).
      # @return [String] SQL for #lateral
      def surname_condition(with_year:)
        surname =
          # (<% is trigram includes: is LHS trigram-similar to a substring of RHS?)
          '(input_row.first_word <% s.cached_author_string OR ' \
            'input_row.last_word <% s.cached_author_string)'
        return surname if !with_year

        's.year BETWEEN input_row.year - ' \
          "#{year_window} AND input_row.year + #{year_window} AND #{surname}"
      end

      # @param indexed [Array] [[row index, InputRow], ...] to gather for
      # @param condition [String] SQL a Source must meet for row `input_row`
      # @param keys [#call] InputRow => its key words (`key1`, ...)
      def lateral(result, indexed, condition, keys: method(:key_words))
        return if indexed.empty?

        restriction_filter =
          ("AND s.id IN (#{restriction.select(:id).to_sql})" if restriction)

        # `input_row` is one row of the input, see #values_sql. The ORDER BY
        # scores how well a Source agrees with it, each term 0..1, all counting
        # the same: it only has to keep the row's Source among those gathered
        # (Candidates orders them, by Candidates::FIELD_WEIGHTS). The surname
        # words match anywhere in the author string, so the first-author and
        # journal terms keep a common surname's co-authored and other-journal
        # Sources from crowding out the row's.
        #
        # Scoring is about half the query's time, so it's skipped when it
        # can't change what's kept: when the row matches GATHER_LIMIT Sources
        # or fewer (all are kept), and, for the journal term, when the row has
        # no journal (the term is the same for every Source).
        ::Source.connection.select_rows(<<~SQL).each { |i, id| result[i] << id }
          SELECT input_row.idx, candidate.id
          FROM (VALUES #{values_sql(indexed, keys)})
            AS input_row(idx, first_word, last_word, first_surname, year,
              volume, first_page, title, journal, unparsed_text,
              #{(1..KEY_WORDS).map { |k| "key#{k}" }.join(', ')})
          CROSS JOIN LATERAL (
            SELECT m.id
            FROM (
              SELECT s.id, s.year, s.cached_author_string, s.journal,
                s.serial_id, s.booktitle, s.volume, s.pages, s.title,
                count(*) OVER () AS matched
              FROM sources s
              WHERE #{condition}
                #{restriction_filter}
            ) m
            ORDER BY
              CASE WHEN m.matched <= #{GATHER_LIMIT} THEN 0 ELSE
                #{SCORE_SQL}
              END DESC,
              m.id
            LIMIT #{GATHER_LIMIT}
          ) candidate
        SQL
      end

      # A one-word surname's last word is NULL rather than the same word
      # again, which would repeat the trigram index probe in
      # #surname_condition (`NULL <% ...` is NULL, so the OR is just the first
      # word; GREATEST ignores NULLs in the ORDER BY).
      def values_sql(indexed, keys)
        indexed.map { |i, r|
          words = ::Utilities::AuthorNames.surname_words(r.surnames.first)
          last_word = words.last unless words.size < 2
          row_keys = keys.call(r)

          '(' + [
            i.to_i,
            text_sql(words.first),
            text_sql(last_word),
            text_sql(r.surnames.first),
            "#{r.year.nil? ? 'NULL' : r.year.to_i}::int",
            text_sql(r.volume&.downcase),
            text_sql(r.first_page),
            text_sql(r.title),
            text_sql(r.journal),
            text_sql(r.unparsed_text),
            *(0...KEY_WORDS).map { |k| text_sql(row_keys[k]) }
          ].join(', ') + ')'
        }.join(', ')
      end

      # @return [String] `value` as a SQL text literal
      def text_sql(value)
        "#{quote(value)}::text"
      end

      def quote(value)
        ::Source.connection.quote(value)
      end

    end
  end
end
