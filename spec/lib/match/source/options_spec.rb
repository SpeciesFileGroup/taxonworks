require 'rails_helper'

describe Match::Source::Options, type: :model do
  # Every option, as a caller (the Match sources task) sends them.
  let(:all) do
    {
      prefer_project_sources: false, year_tolerance: 1,
      match_year_suffix: true, author_scope: 'all', author_matching: 'exact',
      author_max_edits: 2, require_first_author_initials: false,
      min_title_similarity: 0.5, min_journal_similarity: 0.25,
      require_volume: false, require_page: false,
      require_corroboration: false
    }
  end

  specify 'takes every option' do
    expect(described_class.new(**all).to_h).to eq(all)
  end

  specify 'requires every option, there are no defaults' do
    expect { described_class.new(**all.except(:require_page)) }
      .to raise_error(ArgumentError, /require_page/)
  end

  specify 'refuses an unknown option' do
    expect { described_class.new(**all, bogus: 1) }
      .to raise_error(ArgumentError, /bogus/)
  end

  specify 'refuses an unknown choice' do
    expect { described_class.new(**all, author_matching: 'psychic') }
      .to raise_error(ArgumentError, /author_matching/)
  end

  specify 'clamps numbers to their range' do
    o = described_class.new(
      **all, year_tolerance: 9, author_max_edits: 0, min_journal_similarity: -1
    )
    expect([o.year_tolerance, o.author_max_edits, o.min_journal_similarity])
      .to eq([described_class::MAX_YEAR_TOLERANCE, 1, 0.0])
  end

  context '.api' do
    specify 'is the API preset' do
      expect(described_class.api.to_h).to eq(described_class::API_PRESET)
    end

    specify 'has every option' do
      expect { described_class.api }.not_to raise_error
    end
  end
end
