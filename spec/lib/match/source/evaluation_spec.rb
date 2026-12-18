require 'rails_helper'

describe Match::Source::Evaluation, type: :model do
  let(:input) do
    Match::Source::InputRow.new(
      authors: 'Ritzi, C.M. & J.O. Whitaker', year: '2003', title: 'Fleas',
      volume: '96'
    )
  end

  # Agrees on everything the row has, both row authors spelled the same, as
  # from Match::Source::Candidates#call.
  def candidate(id = 1, **overrides)
    {
      source: Struct.new(:id).new(id),
      in_project: false,
      year_difference: 0,
      year_suffix_match: nil,
      first_author_exact: true,
      first_author_distance: 0,
      author_distances: [0, 0],
      matched_author_counts: [2, 2, 2, 2],
      first_author_initials_match: true,
      source_first_author_initials: ['C', 'M'],
      source_author_count: 2,
      title_similarity: 0.9,
      journal_similarity: nil,
      volume_match: true,
      page_match: nil,
      title_required: true,
      doi_match: nil,
      corroborated: true
    }.merge(overrides)
  end

  # Options the rules are checked under ("by default" below), unless an
  # example overrides some; this spec's own, not a caller's preset.
  let(:base_options) do
    {
      prefer_project_sources: true, year_tolerance: 0, match_year_suffix: false,
      author_scope: 'row', author_matching: 'fuzzy', author_max_edits: 1,
      require_first_author_initials: true, min_title_similarity: 0.6,
      min_journal_similarity: 0.0, require_volume: true, require_page: true,
      require_corroboration: true
    }
  end

  def options(**overrides)
    Match::Source::Options.new(**base_options.merge(overrides))
  end

  def evaluation(candidates, row = input, **overrides)
    Match::Source::Evaluation.new(
      { index: 0, input: row, candidates: }, options(**overrides)
    )
  end

  # The one candidate's evaluation.
  def evaluated(row = input, options: {}, **overrides)
    c = candidate(**overrides)
    evaluation([c], row, **options).evaluation_of(c)
  end

  def check(field, row = input, options: {}, **overrides)
    evaluated(row, options:, **overrides)[:checks][field]
  end

  def passes?(row = input, options: {}, **overrides)
    evaluated(row, options:, **overrides)[:passes]
  end

  context 'a candidate' do
    specify 'passes when nothing fails' do
      expect(passes?).to be true
    end

    specify 'passes with a field that differs but isn\'t required' do
      expect(passes?(journal_similarity: 0.2)).to be true
    end

    specify 'fails when a required field fails' do
      expect(passes?(volume_match: false)).to be false
    end

    specify 'passes with the row\'s DOI, whatever fails' do
      expect(passes?(doi_match: true, volume_match: false, year_difference: 3))
        .to be true
    end

  end

  context 'facts' do
    specify 'every check has facts, with a reason' do
      e = evaluated
      expect(e[:facts].keys).to eq(e[:checks].keys)
      expect(e[:facts].values).to all(include(:reason))
    end

    specify 'facts are data, not words' do
      expect(evaluated(year_difference: 2)[:facts][:year])
        .to eq(reason: :years_differ, difference: 2)
      expect(evaluated(first_author_initials_match: false, source_first_author_initials: ['B'])[:facts][:authors])
        .to include(reason: :initials_differ, row_initials: ['C', 'M'], source_initials: ['B'])
    end

    specify 'a title not required says why' do
      expect(evaluated(title_similarity: 0.5, title_required: false)[:facts][:title])
        .to eq(reason: :not_required, similarity: 0.5)
    end

    specify 'authors that pass, with their counts' do
      expect(evaluated[:facts][:authors]).to include(
        reason: :compared, first_author_exact: true,
        matched_count: 2, row_count: 2, source_count: 2
      )
    end
  end

  context 'doi' do
    specify 'not compared' do
      expect(check(:doi)).to eq(:none)
    end

    specify 'the same' do
      expect(check(:doi, doi_match: true)).to eq(:pass)
    end

    specify 'different DOIs are different works' do
      expect(check(:doi, doi_match: false)).to eq(:fail)
    end
  end

  context 'year' do
    specify 'the same' do
      expect(check(:year)).to eq(:pass)
    end

    specify 'not compared when the row has none' do
      row = Match::Source::InputRow.new(authors: 'Ritzi', title: 'Fleas')
      expect(check(:year, row, year_difference: nil)).to eq(:none)
    end

    specify 'fails when the Source has none' do
      expect(check(:year, year_difference: nil)).to eq(:fail)
    end

    specify 'fails a year off, by default' do
      expect(check(:year, year_difference: 1)).to eq(:fail)
    end

    specify 'differs within the tolerance' do
      expect(check(:year, options: { year_tolerance: 1 }, year_difference: 1))
        .to eq(:differs)
    end

    specify 'different suffixes only fail when required' do
      expect(check(:year, year_suffix_match: false)).to eq(:pass)
      expect(
        check(:year, options: { match_year_suffix: true },
          year_suffix_match: false)
      ).to eq(:fail)
    end
  end

  context 'authors' do
    specify 'the same' do
      expect(check(:authors)).to eq(:pass)
    end

    specify 'not compared when the row has none' do
      row = Match::Source::InputRow.new(year: '2003', title: 'Fleas')
      expect(check(:authors, row)).to eq(:none)
    end

    specify 'fails when the Source has none' do
      expect(check(:authors, source_author_count: 0)).to eq(:fail)
    end

    specify 'the first author one edit off differs, by default' do
      expect(
        check(:authors, first_author_exact: false, first_author_distance: 1,
          author_distances: [1, 0])
      ).to eq(:differs)
    end

    specify 'the first author two edits off fails, by default' do
      expect(
        check(:authors, first_author_exact: false, first_author_distance: 2)
      ).to eq(:fail)
    end

    specify 'exact matching fails a first author spelled differently' do
      expect(
        check(:authors, options: { author_matching: 'exact' },
          first_author_exact: false, first_author_distance: 0)
      ).to eq(:fail)
    end

    specify 'folded matching allows no edits' do
      expect(
        check(:authors, options: { author_matching: 'folded' },
          first_author_exact: false, first_author_distance: 1)
      ).to eq(:fail)
    end

    specify 'initials sharing no letter fail, by default' do
      expect(check(:authors, first_author_initials_match: false))
        .to eq(:fail)
    end

    specify 'initials sharing no letter differ when not required' do
      expect(
        check(:authors, options: { require_first_author_initials: false },
          first_author_initials_match: false)
      ).to eq(:differs)
    end

    context 'scope' do
      # One of the two row authors isn't in the Source.
      let(:missing_author) do
        { author_distances: [0, 4], matched_author_counts: [1] * 4 }
      end

      specify 'a row author not in the Source fails, by default' do
        expect(check(:authors, **missing_author)).to eq(:fail)
      end

      specify 'the first author alone may be required' do
        expect(
          check(:authors, options: { author_scope: 'first' }, **missing_author)
        ).to eq(:differs)
      end

      specify 'a Source with more authors differs, by default' do
        expect(check(:authors, source_author_count: 3)).to eq(:differs)
      end

      specify 'a Source with more authors fails when all are required' do
        expect(
          check(:authors, options: { author_scope: 'all' },
            source_author_count: 3)
        ).to eq(:fail)
      end
    end
  end

  context 'title' do
    specify 'similar' do
      expect(check(:title)).to eq(:pass)
    end

    specify 'fails below the minimum' do
      expect(check(:title, title_similarity: 0.5)).to eq(:fail)
    end

    specify 'differs below the minimum when not required' do
      expect(check(:title, title_similarity: 0.5, title_required: false))
        .to eq(:differs)
    end

    specify 'differs at a minimum of 0' do
      expect(
        check(:title, options: { min_title_similarity: 0 },
          title_similarity: 0.1)
      ).to eq(:differs)
    end

    specify 'not compared' do
      expect(check(:title, title_similarity: nil)).to eq(:none)
    end
  end

  context 'journal' do
    specify 'differs when dissimilar, no minimum by default' do
      expect(check(:journal, journal_similarity: 0.3)).to eq(:differs)
    end

    specify 'passes when similar enough to agree' do
      expect(check(:journal, journal_similarity: 0.85)).to eq(:pass)
    end

    specify 'fails below a minimum' do
      expect(
        check(:journal, options: { min_journal_similarity: 0.5 },
          journal_similarity: 0.3)
      ).to eq(:fail)
    end
  end

  context 'volume and page' do
    specify 'a different volume fails, by default' do
      expect(check(:volume, volume_match: false)).to eq(:fail)
    end

    specify 'a different volume differs when not required' do
      expect(
        check(:volume, options: { require_volume: false }, volume_match: false)
      ).to eq(:differs)
    end

    specify 'a different page fails, by default' do
      expect(check(:page, page_match: false)).to eq(:fail)
    end

    specify 'a page not compared' do
      expect(check(:page)).to eq(:none)
    end
  end

  context '#status and #match' do
    specify 'empty for an empty row' do
      e = evaluation([], Match::Source::InputRow.new(verbatim: ' '))
      expect([e.status, e.match]).to eq([:empty, nil])
    end

    specify 'unmatched with no candidates' do
      e = evaluation([])
      expect([e.status, e.match]).to eq([:unmatched, nil])
    end

    specify 'unmatched when none pass' do
      e = evaluation([candidate(year_difference: 1)])
      expect([e.status, e.match]).to eq([:unmatched, nil])
    end

    specify 'matched when one passes' do
      a = candidate(1)
      e = evaluation([a, candidate(2, volume_match: false)])
      expect([e.status, e.match]).to eq([:matched, a])
    end

    specify 'ambiguous when several pass' do
      a = candidate(1)
      e = evaluation([a, candidate(2)])
      expect([e.status, e.match]).to eq([:ambiguous, nil])
    end

    specify 'matched by the only one with the DOI, whatever fails' do
      b = candidate(2, doi_match: true, volume_match: false)
      e = evaluation([candidate(1), b])
      expect([e.status, e.match]).to eq([:matched, b])
    end

    specify 'ambiguous when several have the DOI' do
      e = evaluation(
        [candidate(1, doi_match: true), candidate(2, doi_match: true)]
      )
      expect(e.status).to eq(:ambiguous)
    end

    specify 'options decide' do
      c = candidate(year_difference: 1)
      expect(evaluation([c], year_tolerance: 1).match).to eq(c)
    end

    context 'when several pass' do
      specify 'matched by the only one in the project' do
        b = candidate(2, in_project: true)
        e = evaluation([candidate(1), b, candidate(3)])
        expect([e.status, e.match]).to eq([:matched, b])
      end

      specify 'ambiguous when not preferring the project' do
        b = candidate(2, in_project: true)
        e = evaluation([candidate(1), b], prefer_project_sources: false)
        expect(e.status).to eq(:ambiguous)
      end

      specify 'ambiguous when several are in the project' do
        e = evaluation(
          [candidate(1, in_project: true), candidate(2, in_project: true)]
        )
        expect(e.status).to eq(:ambiguous)
      end

      specify 'not matched by one in the project that doesn\'t pass' do
        e = evaluation(
          [
            candidate(1), candidate(2),
            candidate(3, in_project: true, year_difference: 1)
          ]
        )
        expect(e.status).to eq(:ambiguous)
      end
    end
  end

  context '#listed' do
    specify 'the candidates that pass, the match first' do
      a, b = candidate(1), candidate(2, in_project: true)
      e = evaluation([a, candidate(3, volume_match: false), b])
      expect(e.listed).to eq([b, a])
    end

    specify 'a candidate that isn\'t corroborated doesn\'t pass' do
      c = candidate(corroborated: false)
      expect(evaluation([c]).passes?(c)).to be false
      expect(evaluation([c], require_corroboration: false).passes?(c)).to be true
    end

    specify 'the corroborated ones when none pass' do
      a = candidate(1, volume_match: false)
      c = candidate(3, volume_match: false)
      e = evaluation([a, candidate(2, volume_match: false, corroborated: false), c])
      expect(e.listed).to eq([a, c])
    end
  end
end
