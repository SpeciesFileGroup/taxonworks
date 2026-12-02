require 'rails_helper'

describe Match::Source::Candidates, type: :model do
  let(:project_id) { Current.project_id }

  let!(:source) do
    s = Source::Bibtex.create!(
      bibtex_type: 'article',
      author: 'Müller, J. and van der Merwe, A. and Smith, B.',
      year: 1990,
      title: 'Fleas of the <i>Peromyscus</i> of Indiana',
      journal: 'Journal of Parasitology',
      volume: '96',
      pages: '285-298',
      doi: 'https://doi.org/10.1645/GE-2251.1'
    )
    ProjectSource.create!(source: s, project_id:)
    s
  end

  let!(:other_source) do
    Source::Bibtex.create!(
      bibtex_type: 'article',
      author: 'Müller, J.',
      year: 1991,
      title: 'Something else entirely',
      journal: 'Zootaxa'
    )
  end

  def candidates(rows, **opts)
    Match::Source::Candidates.new(rows:, project_id:, **opts).call
  end

  def candidate_for(result, s)
    result[:candidates].detect { |c| c[:source].id == s.id }
  end

  specify 'returns each row as parsed' do
    r = candidates([{ authors: 'Müller, J.', year: '1990' }]).first
    expect(r[:input].surnames).to eq(['Müller'])
  end

  specify 'returns one result per row, in order' do
    r = candidates([{ authors: 'Müller', year: '1990' }, { verbatim: '' }])
    expect(r.map { |x| x[:index] }).to eq([0, 1])
    expect(r.last[:candidates]).to eq([])
  end

  context 'empty rows' do
    specify 'when every row is empty, each is returned without candidates' do
      r = candidates([{ verbatim: '' }, { authors: ' ', year: '' }])
      expect(r.map { |x| x[:index] }).to eq([0, 1])
      expect(r.map { |x| x[:candidates] }).to eq([[], []])
    end

    specify 'a row empty once parsed gets no candidates' do
      r = candidates([{ year: 'n.d.' }, { verbatim: '<br>' }])
      expect(r.map { |x| x[:candidates] }).to eq([[], []])
    end

    specify 'blank fields are ignored beside given ones' do
      r = candidates(
        [{ authors: 'Müller, J.', year: '1990', title: '', doi: ' ' }]
      ).first
      expect(r[:candidates].first[:source].id).to eq(source.id)
      expect(r[:candidates].first[:title_similarity]).to be_nil
      expect(r[:candidates].first[:doi_match]).to be_nil
    end

    specify 'an empty row between others keeps every row aligned' do
      r = candidates([
        { authors: 'Müller, J.', year: '1991' },
        { verbatim: '' },
        { authors: 'Müller, J.', year: '1990' }
      ])
      expect(r[1][:candidates]).to eq([])
      expect(r[0][:candidates].first[:source].id).to eq(other_source.id)
      expect(r[2][:candidates].first[:source].id).to eq(source.id)
    end

    specify 'with no rows' do
      expect(candidates([])).to eq([])
    end
  end

  context 'author and year' do
    let(:result) { candidates([{ authors: 'Müller, J.', year: '1990' }]).first }

    specify 'finds the Source' do
      expect(candidate_for(result, source)).to be_truthy
    end

    specify 'reports the year difference' do
      expect(candidate_for(result, source)[:year_difference]).to eq(0)
      expect(candidate_for(result, other_source)[:year_difference]).to eq(1)
    end

    specify 'reports an exact first author' do
      c = candidate_for(result, source)
      expect(c[:first_author_exact]).to be true
      expect(c[:first_author_distance]).to eq(0)
    end

    specify 'orders the best candidate first' do
      expect(result[:candidates].first[:source].id).to eq(source.id)
    end

    specify 'does not find Sources outside the year window' do
      r = candidates([{ authors: 'Müller', year: '1980' }], year_window: 2)
      expect(r.first[:candidates]).to eq([])
    end
  end

  context 'author comparison' do
    specify 'without diacritics' do
      c = candidate_for(
        candidates([{ authors: 'Muller', year: '1990' }]).first, source
      )
      expect(c[:first_author_exact]).to be false
      expect(c[:first_author_distance]).to eq(0)
    end

    specify 'misspelled' do
      c = candidate_for(
        candidates([{ authors: 'Mueller', year: '1990' }]).first, source
      )
      expect(c[:first_author_distance]).to eq(1)
    end

    # A Source's surnames (cached_author_string) are without their particles,
    # its citation (cached) is with them, sometimes capitalized.
    context 'a first author with a particle' do
      let!(:particle_source) do
        Source::Bibtex.create!(
          bibtex_type: 'article', author: 'di Caporiacco, L.', year: 1930,
          title: 'Un nuovo Opilione cavernicolo'
        )
      end

      def first_author_exact(authors)
        candidate_for(
          candidates([{ authors:, year: '1930' }]).first, particle_source
        )[:first_author_exact]
      end

      specify 'is exact with its particle' do
        expect(first_author_exact('di Caporiacco, L.')).to be true
      end

      specify 'is exact with its particle capitalized' do
        expect(first_author_exact('Di Caporiacco, L.')).to be true
      end

      specify 'is exact with its particle after the initials' do
        expect(first_author_exact('Caporiacco, L.di')).to be true
      end

      specify 'is exact without its particle' do
        expect(first_author_exact('Caporiacco, L.')).to be true
      end

      specify 'is not exact with the surname in another case' do
        expect(first_author_exact('di caporiacco, L.')).to be false
      end
    end

    specify 'all authors, particles ignored' do
      c = candidate_for(
        candidates([{
          authors: 'Muller, J., A. van der Merwe & B. Smith', year: '1990'
        }]).first,
        source
      )
      expect(c[:author_distances]).to eq([0, 0, 0])
      expect(c[:source_author_count]).to eq(3)
    end

    specify 'an author not in the Source' do
      c = candidate_for(
        candidates([{ authors: 'Müller & Jones', year: '1990' }]).first,
        source
      )
      expect(c[:author_distances].first).to eq(0)
      expect(c[:author_distances].last).to be > 2
    end
  end

  specify 'finds a Source whose first surname is also a particle' do
    du = Source::Bibtex.create!(
      bibtex_type: 'article', author: 'Du, X. and Ding, Y.', year: 1991,
      title: 'Notes'
    )
    r = candidates([{ authors: 'Du & Ding', year: '1991' }]).first
    expect(candidate_for(r, du)).to be_truthy
  end

  context 'year suffix' do
    def suffix_match(row_year)
      source.update_column(:year_suffix, 'a')
      r = candidates([{ authors: 'Müller', year: row_year }]).first
      candidate_for(r, source)[:year_suffix_match]
    end

    specify 'agrees whatever the case' do
      expect(suffix_match('1990a')).to be true
      expect(suffix_match('1990A')).to be true
    end

    specify 'disagrees when different' do
      expect(suffix_match('1990b')).to be false
    end
  end

  context 'compound surnames' do
    let!(:garcia_lopez) do
      Source::Bibtex.create!(
        bibtex_type: 'article', author: 'García López, J.', year: 2001,
        title: 'Cicadellidae of Spain'
      )
    end

    let!(:ravizza) do
      Source::Bibtex.create!(
        bibtex_type: 'article', author: 'Ravizza, C.', year: 2002,
        title: 'Plecoptera of Italy'
      )
    end

    specify 'a row citing only the first surname finds the Source' do
      r = candidates([{ authors: 'García, J.', year: '2001' }]).first
      expect(candidate_for(r, garcia_lopez)[:first_author_distance]).to eq(0)
    end

    specify 'a row citing only the last surname finds the Source' do
      r = candidates([{ authors: 'López, J.', year: '2001' }]).first
      expect(candidate_for(r, garcia_lopez)[:first_author_distance]).to eq(0)
    end

    specify 'a row with the compound finds a Source with its first surname' do
      r = candidates(
        [{ authors: 'Ravizza Dematteis, C.', year: '2002' }]
      ).first
      expect(candidate_for(r, ravizza)[:first_author_distance]).to eq(0)
    end

    specify 'a particle is not a surname word' do
      r = candidates([{ authors: 'van, A.', year: '1990' }]).first
      expect(candidate_for(r, source)).to be_nil
    end
  end

  context 'first author initials' do
    let!(:smit_b) do
      Source::Bibtex.create!(bibtex_type: 'article', author: 'Smit, B.', year: 1964)
    end

    let!(:smit_fgam) do
      Source::Bibtex.create!(
        bibtex_type: 'article',
        author: 'Smit, Franciscus Gerardus Albertus Maria and Jones, A.',
        year: 1964
      )
    end

    let!(:smit_no_given) do
      Source::Bibtex.create!(bibtex_type: 'article', author: 'Smit', year: 1964)
    end

    let(:result) { candidates([{ authors: 'Smit, F.G.A.M.', year: '1964' }]).first }

    specify 'conflicting initials do not match' do
      expect(candidate_for(result, smit_b)[:first_author_initials_match])
        .to be false
    end

    specify 'initials agree with full given names' do
      expect(candidate_for(result, smit_fgam)[:first_author_initials_match])
        .to be true
    end

    specify 'a Source without given names is not compared' do
      expect(candidate_for(result, smit_no_given)[:first_author_initials_match])
        .to be_nil
    end

    specify 'a row without initials is not compared' do
      r = candidates([{ authors: 'Smit', year: '1964' }]).first
      expect(candidate_for(r, smit_b)[:first_author_initials_match]).to be_nil
    end

    specify 'fewer initials agree with more' do
      r = candidates([{ authors: 'Smit, F.', year: '1964' }]).first
      expect(candidate_for(r, smit_fgam)[:first_author_initials_match]).to be true
    end

    specify 'any shared initial agrees, e.g. a later given name' do
      jordan = Source::Bibtex.create!(
        bibtex_type: 'article',
        author: 'Jordan, Heinrich Ernst Karl and Rothschild, Nathaniel Charles',
        year: 1923
      )
      r = candidates([{ authors: 'Jordan, K. & N.C. Rothschild', year: '1923' }])
      expect(candidate_for(r.first, jordan)[:first_author_initials_match])
        .to be true
    end

    specify 'reports the Source initials' do
      expect(candidate_for(result, smit_fgam)[:source_first_author_initials])
        .to eq(%w{F G A M})
    end
  end

  context 'other fields' do
    let(:c) do
      candidate_for(
        candidates([{
          authors: 'Müller', year: '1990',
          title: 'Fleas of the Peromyscus of Indiana',
          journal: 'J Parasitology',
          volume: '96(2):285-298'
        }]).first,
        source
      )
    end

    specify 'title similarity' do
      expect(c[:title_similarity]).to eq(1.0)
    end

    specify 'journal similarity' do
      expect(c[:journal_similarity]).to be_between(0.3, 1.0)
    end

    specify 'volume and page' do
      expect(c[:volume_match]).to be true
      expect(c[:page_match]).to be true
    end

    context 'when the Source volume includes the issue' do
      def volume_match(source_volume, row_volume)
        source.update_column(:volume, source_volume)
        candidate_for(
          candidates([{
            authors: 'Müller', year: '1990', volume: row_volume
          }]).first,
          source
        )[:volume_match]
      end

      specify 'the same volume matches' do
        expect(volume_match('96(2)', '96(2):285-298')).to be true
        expect(volume_match(' 96 (2)', '96')).to be true
      end

      specify 'a different volume does not' do
        expect(volume_match('97(2)', '96(2):285-298')).to be false
      end
    end

    specify 'fields missing from the input are nil' do
      c = candidate_for(
        candidates([{ authors: 'Müller', year: '1990' }]).first, source
      )
      expect(c[:title_similarity]).to be_nil
      expect(c[:volume_match]).to be_nil
      expect(c[:doi_match]).to be_nil
    end
  end

  context 'corroborated' do
    # Both Sources are by Müller, within the year window of 1992, so they're
    # gathered for each row here; neither has the same year. The first author
    # agrees, so one more agreeing field corroborates.
    context 'when the first author agrees' do
      def corroborated(row)
        r = candidates([{ authors: 'Müller', year: '1992', **row }]).first
        [source, other_source].map { |s| candidate_for(r, s)[:corroborated] }
      end

      specify 'not by the authors alone' do
        expect(corroborated({})).to eq([false, false])
      end

      specify 'not when other fields are compared but disagree' do
        expect(
          corroborated(title: 'A monograph of the moths', volume: '12')
        ).to eq([false, false])
      end

      specify 'by the same year' do
        expect(corroborated(year: '1991')).to eq([false, true])
      end

      specify 'by a similar journal' do
        expect(corroborated(journal: 'Journal of Parasitology'))
          .to eq([true, false])
      end

      specify 'by the same volume' do
        expect(corroborated(volume: '96')).to eq([true, false])
      end

      specify 'by the same first page' do
        expect(corroborated(pages: '285-298')).to eq([true, false])
      end

      specify 'within one edit' do
        r = candidates([{ authors: 'Müler', year: '1991' }]).first
        expect(candidate_for(r, other_source)[:corroborated]).to be true
      end
    end

    # `Smith` is the Source's third author, not its first.
    context 'when the first author does not agree' do
      def corroborated(row)
        r = candidates([{ authors: 'Smith', **row }]).first
        candidate_for(r, source)[:corroborated]
      end

      specify 'not by one field' do
        expect(corroborated(year: '1990')).to be false
        expect(corroborated(year: '1992', volume: '96')).to be false
      end

      specify 'by two fields' do
        expect(corroborated(year: '1990', volume: '96')).to be true
        expect(corroborated(year: '1992', volume: '96', pages: '285'))
          .to be true
      end

      specify 'by a similar title alone' do
        expect(
          corroborated(
            year: '1992', title: 'Fleas of the Peromyscus of Indiana'
          )
        ).to be true
      end

      specify 'not by a title only somewhat similar' do
        expect(corroborated(year: '1992', title: 'Fleas of Ohio')).to be false
      end

      specify 'by the same DOI alone' do
        expect(corroborated(year: '1992', doi: '10.1645/ge-2251.1')).to be true
      end
    end
  end

  # `source`'s pages are 285-298.
  context 'a page within the Source\'s range' do
    def page_match(pages)
      r = candidates(
        [{ authors: 'Müller', year: '1990', volume: '96', pages: }]
      ).first
      candidate_for(r, source)[:page_match]
    end

    specify 'agrees' do
      expect(page_match('290')).to be true
      expect(page_match('298')).to be true
    end

    specify 'past the range disagrees' do
      expect(page_match('299')).to be false
      expect(page_match('284')).to be false
    end
  end

  # `pages` is free text: a page agrees when it's within any of the pages or
  # ranges read from it.
  context 'free-text Source pages' do
    def page_comparison(source_pages, pages)
      source.update_columns(pages: source_pages)
      r = candidates(
        [{ authors: 'Müller', year: '1990', volume: '96', pages: }]
      ).first
      candidate_for(r, source)
    end

    def page_match(source_pages, pages)
      page_comparison(source_pages, pages)[:page_match]
    end

    let(:listed) { 'i, v-vii, 19, 77-100, plate 4' }

    specify 'a page within a later range agrees' do
      expect(page_match(listed, '80')).to be true
    end

    specify 'a page listed alone agrees' do
      expect(page_match(listed, '19')).to be true
    end

    specify 'a page in none of them disagrees' do
      expect(page_match(listed, '50')).to be false
    end

    specify 'a plate number is not a page' do
      expect(page_match(listed, '4')).to be false
    end

    specify 'a page within a page count agrees' do
      expect(page_match('xii + 248 pp.', '152')).to be true
    end

    specify 'a page within an abbreviated range agrees' do
      expect(page_match('341-4, 361-4', '363')).to be true
    end

    context 'pages with no page number' do
      specify 'are not compared' do
        expect(page_match('i-iv', '2')).to be_nil
        expect(page_match('e14793', '14793')).to be_nil
      end
    end
  end

  # A citation without a title (`Author year. Journal vol: page`): what's
  # left of it is the journal, not the title.
  context 'a verbatim citation without a title' do
    def candidate(verbatim)
      candidate_for(candidates([{ verbatim: }]).first, source)
    end

    specify 'the title is not required when volume and page agree' do
      c = candidate('Müller 1990. Journal of Parasitology 96: 290.')
      expect(c[:title_required]).to be false
    end

    specify 'the title is required without a volume and page' do
      c = candidate('Müller 1990. Journal of Parasitology.')
      expect(c[:title_required]).to be true
    end

    specify 'the title is required when the page disagrees' do
      c = candidate('Müller 1990. Journal of Parasitology 96: 400.')
      expect(c[:title_required]).to be true
    end

    specify 'a title given as a field is required' do
      c = candidate_for(
        candidates([{
          authors: 'Müller', year: '1990', title: 'Something else',
          volume: '96', pages: '285'
        }]).first,
        source
      )
      expect(c[:title_required]).to be true
    end
  end

  # A book chapter is in a book, not a journal: its booktitle is compared
  # as the journal is. Its `journal` here holds something else, as found.
  context 'a book chapter\'s booktitle' do
    let!(:chapter) do
      Source::Bibtex.create!(
        bibtex_type: 'inbook', author: 'Abdurakhimov, K.A.', year: 1982,
        title: 'Feeding relationships of Auchenorrhyncha', pages: '20-34',
        booktitle: 'Harmful and Beneficial Insects: Collected Scientific Papers',
        journal: "Vredny'e i polezny'e nasekomy'e: Sb. nauchn. tr. S.20-34"
      )
    end

    specify 'is compared with the row\'s journal' do
      r = candidates([{
        authors: 'Abdurakhimov', year: '1982',
        journal: 'Harmful and Beneficial Insects: Collected Scientific Papers'
      }]).first
      expect(candidate_for(r, chapter)[:journal_similarity]).to eq(1.0)
    end

    specify 'is looked for in a verbatim citation' do
      r = candidates([{
        verbatim: 'Abdurakhimov, K.A. (1982) Feeding relationships of ' \
          'Auchenorrhyncha. In Harmful and Beneficial Insects: Collected ' \
          'Scientific Papers. Tashkent. pp. 20–34.'
      }]).first
      c = candidate_for(r, chapter)
      expect(c[:journal_similarity]).to be > 0.9
      expect(c[:page_match]).to be true
    end
  end

  context 'doi' do
    specify 'matches with no author or year' do
      c = candidate_for(
        candidates([{ doi: '10.1645/ge-2251.1' }]).first, source
      )
      expect(c[:doi_match]).to be true
    end
  end

  context 'verbatim' do
    specify 'finds the Source' do
      r = candidates([{
        verbatim: 'Muller, J., van der Merwe, A. & Smith, B. 1990. Fleas ' \
          'of the Peromyscus of Indiana. J. Parasitology 96(2): 285-298.'
      }]).first
      c = candidate_for(r, source)
      expect(r[:candidates].first[:source].id).to eq(source.id)
      expect(c[:volume_match]).to be true
      expect(c[:title_similarity]).to be > 0.8
    end

    specify 'with no parseable year or author, falls back to text' do
      r = candidates([{
        verbatim: 'Fleas of the Peromyscus of Indiana. J. Parasitology'
      }]).first
      expect(candidate_for(r, source)).to be_truthy
    end
  end

  context 'when more Sources match than are gathered' do
    before { stub_const('Match::Source::Gather::GATHER_LIMIT', 1) }

    specify 'prefers Sources whose first author is the row\'s' do
      co_authored = Source::Bibtex.create!(
        bibtex_type: 'article',
        author: 'Smith, A. and Müller, J.',
        year: 1990,
        title: 'Ticks of Ohio and Kentucky'
      )

      # The title partly agrees with the co-authored Source, so only the
      # first author tips it.
      r = candidates(
        [{ authors: 'Müller, J.', year: '1990', title: 'Ticks of Ohio' }]
      ).first
      expect(candidate_for(r, source)).to be_truthy
      expect(candidate_for(r, co_authored)).to be_nil
    end

    specify 'prefers Sources in the row\'s journal' do
      in_zootaxa = Source::Bibtex.create!(
        bibtex_type: 'article',
        author: 'Müller, J.',
        year: 1990,
        title: 'In Zootaxa',
        journal: 'Zootaxa'
      )

      r = candidates(
        [{ authors: 'Müller, J.', year: '1990', journal: 'Zootaxa' }]
      ).first
      expect(candidate_for(r, in_zootaxa)).to be_truthy
      expect(candidate_for(r, source)).to be_nil
    end

    specify 'breaks ties the same way every time' do
      tied = 3.times.map { |i|
        Source::Bibtex.create!(
          bibtex_type: 'article', author: 'Weber, K.', year: 2001,
          title: "Tied #{i}"
        )
      }

      ids = 3.times.map {
        candidates([{ authors: 'Weber', year: '2001' }])
          .first[:candidates].map { |c| c[:source].id }
      }
      expect(ids.uniq).to eq([[tied.map(&:id).min]])
    end

    specify 'compares the journal to the Source\'s serial' do
      serial = Serial.create!(name: 'Zootaxa')
      in_zootaxa = Source::Bibtex.create!(
        bibtex_type: 'article',
        author: 'Müller, J.',
        year: 1990,
        title: 'In Zootaxa',
        serial:
      )

      r = candidates(
        [{ authors: 'Müller, J.', year: '1990', journal: 'Zootaxa' }]
      ).first
      expect(candidate_for(r, in_zootaxa)).to be_truthy
    end
  end

  context 'long input text' do
    let(:long) { Array.new(2000) { |i| "qzwxv#{i}" }.join(' ') }

    # @return [Array] the SQL gathering ran
    def gather_sql(rows)
      sql = []
      callback = ->(*, payload) { sql << payload[:sql] }
      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
        candidates(rows)
      end
      sql
    end

    specify 'is matched' do
      r = candidates([
        { verbatim: long },
        { authors: long.delete(' '), title: long, journal: long, year: '1990' }
      ])
      expect(r.map { |x| x[:candidates] }).to eq([[], []])
    end

    specify 'gathering queries time out' do
      timeouts = gather_sql([{ verbatim: long }])
        .grep(/statement_timeout/).map { |s| s[/\d+/].to_i }
      expect(timeouts).to eq([Match::Source::Gather::STATEMENT_TIMEOUT_MS])
    end
  end

  context 'a DOI on several Sources' do
    # A case variant gets past the uniqueness validation.
    let!(:copy) do
      Source::Bibtex.create!(
        bibtex_type: 'article', author: 'Müller, J.', year: 1990,
        title: 'Fleas of the Peromyscus of Indiana',
        doi: '10.1645/ge-2251.1'
      )
    end

    specify 'gathers every one' do
      r = candidates([{ doi: '10.1645/GE-2251.1' }]).first
      expect(r[:candidates].map { |c| c[:source].id })
        .to contain_exactly(source.id, copy.id)
    end

    specify 'limit_to_project gathers only the project\'s' do
      r = candidates(
        [{ doi: '10.1645/GE-2251.1' }], limit_to_project: true
      ).first
      expect(r[:candidates].map { |c| c[:source].id }).to eq([source.id])
    end
  end

  specify 'a volume label is not part of the volume' do
    r = candidates(
      [{ authors: 'Müller', year: '1990', volume: 'Vol. 96' }]
    ).first
    expect(candidate_for(r, source)[:volume_match]).to be true
  end

  context 'matched author counts, per max edits' do
    def counts(authors)
      candidate_for(
        candidates([{ authors:, year: '1990' }]).first, source
      )[:matched_author_counts]
    end

    specify 'row authors found in the Source' do
      expect(counts('Müller & Smith')).to eq([2, 2, 2, 2])
    end

    specify 'misspellings are found once enough edits are allowed' do
      expect(counts('Mueller & Smyth')).to eq([0, 2, 2, 2])
    end

    specify 'each Source author pairs with one row author' do
      expect(counts('Müller, Müller & Smith')).to eq([2, 2, 2, 2])
    end

    # With 1 edit, Smith is close to both Source authors, Smyth only to Smyth:
    # pairing Smith with the first close one (Smyth) would leave Smyth
    # nothing, so Smith has to move to Smit.
    specify 'a row author moves to another Source author to free one' do
      smyth_smit = Source::Bibtex.create!(
        bibtex_type: 'article', author: 'Smyth, A. and Smit, B.',
        year: 1990, title: 'Smyth and Smit'
      )
      r = candidates([{ authors: 'Smith & Smyth', year: '1990' }]).first
      expect(candidate_for(r, smyth_smit)[:matched_author_counts])
        .to eq([1, 2, 2, 2])
    end
  end

  specify 'a Source author BibTeX can\'t parse has no initials' do
    allow(BibTeX::Names).to receive(:parse).and_return(nil)
    r = candidates([{ authors: 'Müller, J.', year: '1990' }]).first
    expect(candidate_for(r, source)[:source_first_author_initials]).to eq([])
  end

  context 'project scope' do
    specify 'all Sources by default, flagging those in the project' do
      r = candidates([{ authors: 'Müller', year: '1990' }]).first
      expect(candidate_for(r, source)[:in_project]).to be true
      expect(candidate_for(r, other_source)[:in_project]).to be false
    end

    specify 'the ProjectSource of those in the project, to remove them' do
      r = candidates([{ authors: 'Müller', year: '1990' }]).first
      expect(candidate_for(r, source)[:project_source_id])
        .to eq(source.project_sources.find_by(project_id:).id)
      expect(candidate_for(r, other_source)[:project_source_id]).to be_nil
    end

    specify 'limit_to_project' do
      r = candidates(
        [{ authors: 'Müller', year: '1990' }], limit_to_project: true
      ).first
      expect(candidate_for(r, other_source)).to be_nil
      expect(candidate_for(r, source)).to be_truthy
    end
  end

  context 'restrict_to' do
    def ids(result)
      result[:candidates].map { |c| c[:source].id }
    end

    let(:only_other) { ::Source.where(id: other_source.id) }

    context 'gathering' do
      before { stub_const('Match::Source::Candidates::COMPARE_ALL_LIMIT', 0) }

      specify 'by surname, only the restriction\'s Sources' do
        r = candidates(
          [{ authors: 'Müller', year: '1990' }], restrict_to: only_other
        ).first
        expect(ids(r)).to eq([other_source.id])
      end

      specify 'by DOI, only the restriction\'s Sources' do
        r = candidates(
          [{ doi: '10.1645/GE-2251.1' }], restrict_to: only_other
        ).first
        expect(ids(r)).to eq([])
      end

      context 'by whole text' do
        # No surname, so only the whole text finds a Source.
        let(:row) { { verbatim: 'Fleas of the Peromyscus of Indiana. Journal of Parasitology 96: 285-298.' } }

        # No Source has the surname, so only the whole text finds one.
        let(:unknown_author_row) do
          {
            verbatim: 'Qzxw, J., van der Merwe, A. & Smith, B. 1990. Fleas of ' \
              'the Peromyscus of Indiana. Journal of Parasitology 96: 285-298.'
          }
        end

        # @return [Array<String>] the whole-text gathering queries
        def whole_text_sql(rows)
          sql = []
          callback = ->(*, payload) { sql << payload[:sql] }
          ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') do
            candidates(rows)
          end
          sql.grep(/input_row\.key1 <%/)
        end

        def key_words(row)
          Match::Source::Gather.new(indexed_rows: [], restriction: nil, year_window: 2)
            .send(:key_words, Match::Source::InputRow.new(**row))
        end

        # A whole citation can't be looked up selectively, its rarest words
        # can (the trigram index on `cached`).
        specify 'looks up the row\'s key words' do
          expect(whole_text_sql([row]).first)
            .to include('input_row.key1 <% s.cached AND input_row.key2 <% s.cached')
        end

        specify 'key words are the longest uncommon words, not in URLs' do
          expect(key_words(row)).to eq(%w{parasitology peromyscus})
          expect(
            key_words(title: 'Sphingidae of Ohio. https://www.biodiversitylibrary.org/item/1')
          ).to eq(%w{sphingidae})
        end

        # The longest words are the journal's, spelled out where the Source
        # abbreviates it, and the title's find the Source.
        specify 'looks up the title\'s key words too' do
          r = candidates([{
            verbatim: 'Fleas of the Peromyscus of Indiana. Zeitschrift ' \
              'Wissenschaftliche Parasitenkundliche Mitteilungen 96: 285-298.'
          }]).first
          expect(ids(r)).to include(source.id)
        end

        specify 'a text without key words isn\'t looked up' do
          r = candidates([{ verbatim: 'The Journal of the Society. 96' }]).first
          expect(r[:candidates]).to eq([])
          expect(whole_text_sql([{ verbatim: 'The Journal of the Society. 96' }])).to eq([])
        end

        specify 'restricted, finds the restriction\'s Source' do
          r = candidates([row], restrict_to: ::Source.where(id: [source.id, other_source.id])).first
          expect(ids(r)).to include(source.id)
        end

        specify 'only the restriction\'s Sources' do
          expect(ids(candidates([row]).first)).to include(source.id)
          expect(ids(candidates([row], restrict_to: only_other).first))
            .not_to include(source.id)
        end

        specify 'unrestricted, for a row whose surname found nothing' do
          expect(ids(candidates([unknown_author_row]).first)).to include(source.id)
        end

        specify 'restricted, for a row whose surname found nothing' do
          r = candidates(
            [unknown_author_row],
            restrict_to: ::Source.where(id: [source.id, other_source.id])
          ).first
          expect(ids(r)).to include(source.id)
        end
      end

      specify 'with limit_to_project, the project\'s Sources in it' do
        r = candidates(
          [{ authors: 'Müller', year: '1990' }],
          restrict_to: ::Source.where(id: [source.id, other_source.id]),
          limit_to_project: true
        ).first
        expect(ids(r)).to eq([source.id])
      end
    end

    context 'of at most COMPARE_ALL_LIMIT Sources' do
      let(:unlike) { [{ authors: 'Xyzzy', year: '1850' }] }
      let(:both) { ::Source.where(id: [source.id, other_source.id]) }

      # Gathering wouldn't look up a row without authors or a title.
      specify 'compares every one, keeping those with some agreement' do
        row = [{ journal: 'Journal of Parasitology', volume: '96', pages: '285' }]
        expect(ids(candidates(row).first)).to eq([])
        expect(ids(candidates(row, restrict_to: both).first)).to eq([source.id])
      end

      specify 'none that agree with nothing' do
        expect(ids(candidates(unlike, restrict_to: both).first)).to eq([])
        expect(ids(candidates([{ year: '1990' }], restrict_to: both).first)).to eq([])
      end

      # A small project isn't a curator's pick.
      specify 'not for limit_to_project alone' do
        expect(ids(candidates([{ year: '1990' }], limit_to_project: true).first)).to eq([])
      end

      specify 'with limit_to_project, the project\'s Sources in it' do
        row = [{ authors: 'Müller', year: '1990' }]
        expect(ids(candidates(row, restrict_to: both).first))
          .to include(source.id, other_source.id)
        expect(
          ids(candidates(row, restrict_to: both, limit_to_project: true).first)
        ).to eq([source.id])
      end

      specify 'not when the restriction is larger' do
        row = [{ journal: 'Journal of Parasitology', volume: '96', pages: '285' }]
        stub_const('Match::Source::Candidates::COMPARE_ALL_LIMIT', 1)
        expect(ids(candidates(row, restrict_to: both).first)).to eq([])
      end

      specify 'empty rows still get no candidates' do
        r = candidates([{ verbatim: '' }], restrict_to: both).first
        expect(ids(r)).to eq([])
      end
    end

    specify 'must be a relation of Source' do
      expect {
        candidates([{ authors: 'Müller' }], restrict_to: ::Otu.all)
      }.to raise_error(ArgumentError, /relation of Source/)
    end
  end
end
