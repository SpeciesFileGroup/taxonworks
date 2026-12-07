require 'rails_helper'

# Toggling, moving, or removing an original Citation on a TaxonName must
# refresh all of its author/year cached values (#5213).
describe 'Citation, original, TaxonName cached values', type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
  let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus, year_of_publication: 1870) }
  let(:species2) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus, year_of_publication: 1880) }

  let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1900) }

  def values(taxon_name)
    taxon_name.reload.slice(:cached_author_year, :cached_author, :cached_nomenclature_date).symbolize_keys
  end

  # What #set_cached calculates
  def calculated(taxon_name)
    TaxonName.find(taxon_name.id).send(:set_cached)
    values(taxon_name)
  end

  context 'created as original' do
    before { Citation.create!(citation_object: species, source:, is_original: true) }

    specify 'cached_author_year' do
      expect(species.reload.cached_author_year).to eq('Smith, 1870')
    end

    specify 'cached_author' do
      expect(species.reload.cached_author).to eq('Smith')
    end

    specify 'matches #set_cached' do
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'toggled to original' do
    let!(:citation) { Citation.create!(citation_object: species, source:, is_original: false) }

    before { citation.update!(is_original: true) }

    specify 'cached_author' do
      expect(species.reload.cached_author).to eq('Smith')
    end

    specify 'matches #set_cached' do
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'toggled from original' do
    let!(:citation) { Citation.create!(citation_object: species, source:, is_original: true) }

    before { citation.update!(is_original: false) }

    specify 'cached_author_year' do
      expect(species.reload.cached_author_year).to eq('1870')
    end

    specify 'cached_nomenclature_date' do
      expect(species.reload.cached_nomenclature_date).to eq(Date.new(1870, 12, 31))
    end

    specify 'matches #set_cached' do
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'original destroyed' do
    let!(:citation) { Citation.create!(citation_object: species, source:, is_original: true) }

    before { citation.destroy! }

    specify 'cached_author_year' do
      expect(species.reload.cached_author_year).to eq('1870')
    end

    specify 'matches #set_cached' do
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'original moved to another name' do
    let!(:citation) { Citation.create!(citation_object: species, source:, is_original: true) }

    before { citation.update!(citation_object: species2) }

    specify 'the new name' do
      expect(species2.reload.cached_author_year).to eq('Smith, 1880')
    end

    specify 'the former name' do
      expect(species.reload.cached_author_year).to eq('1870')
    end

    specify 'both match #set_cached' do
      v1, v2 = values(species), values(species2)
      expect([calculated(species), calculated(species2)]).to eq([v1, v2])
    end
  end

  context 'not original, no change' do
    specify 'does not touch the name' do
      species
      expect {
        Citation.create!(citation_object: species, source:, is_original: false)
      }.not_to change { values(species) }
    end
  end

  # Names whose authorship derives from the cited name (#5213)
  context 'author dependants, original citation destroyed' do
    include_context 'author dependants'

    before { Citation.find(species.origin_citation.id).destroy! }

    specify 'Combination matches #set_cached' do
      v = author_values(combination)
      expect(calculated_author_values(combination)).to eq(v)
    end

    specify 'misspelling matches #set_cached' do
      v = author_values(misspelling)
      expect(calculated_author_values(misspelling)).to eq(v)
    end

    specify 'misapplication' do
      expect(misapplication.reload.cached_author_year).to eq('Jones, 2000')
      expect(misapplication.cached_author).to eq('Jones')
    end
  end
end
