require 'rails_helper'

# A change to a Source's author string (cached_author_string) refreshes
# the author cached values of TaxonNames citing it as original (#5213).
describe Source::Bibtex, type: :model, group: [:sources, :nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }

  let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1900) }
  let!(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus, origin_citation_attributes: {source:}) }

  let(:smyth) { Person::Vetted.create!(last_name: 'Smyth', first_name: 'J.') }
  let(:jones) { Person::Vetted.create!(last_name: 'Jones', first_name: 'K.') }

  def values(taxon_name)
    taxon_name.reload.slice(:cached_author_year, :cached_author, :cached_nomenclature_date).symbolize_keys
  end

  # What #set_cached calculates
  def calculated(taxon_name)
    TaxonName.find(taxon_name.id).send(:set_cached)
    values(taxon_name)
  end

  specify 'starting values' do
    expect(species.reload.cached_author_year).to eq('Smith, 1900')
  end

  context 'author string changed' do
    before { Source.find(source.id).update!(author: 'Smyth, J.') }

    specify 'cached_author' do
      expect(species.reload.cached_author).to eq('Smyth')
    end

    specify 'cached_author_year' do
      expect(species.reload.cached_author_year).to eq('Smyth, 1900')
    end

    specify 'matches #set_cached' do
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'author people added' do
    before { Source.find(source.id).update!(roles_attributes: [{type: 'SourceAuthor', person: smyth}, {type: 'SourceAuthor', person: jones}]) }

    specify 'cached_author_year' do
      expect(species.reload.cached_author_year).to eq('Smyth & Jones, 1900')
    end

    specify 'matches #set_cached' do
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'with author people' do
    before { Source.find(source.id).update!(roles_attributes: [{type: 'SourceAuthor', person: smyth}, {type: 'SourceAuthor', person: jones}]) }

    specify 'author person renamed' do
      Person.find(smyth.id).update!(last_name: 'Smythe')
      expect(species.reload.cached_author_year).to eq('Smythe & Jones, 1900')
    end

    specify 'an author person removed' do
      s = Source.find(source.id)
      s.update!(roles_attributes: [{id: s.author_roles.find_by(person: jones).id, _destroy: true}])
      expect(species.reload.cached_author_year).to eq('Smyth, 1900')
    end

    specify 'all author people removed' do
      s = Source.find(source.id)
      s.update!(roles_attributes: s.author_roles.map { |r| {id: r.id, _destroy: true} })
      v = values(species)
      expect(calculated(species)).to eq(v)
    end
  end

  context 'not an author change' do
    specify 'does not touch the name' do
      expect {
        Source.find(source.id).update!(title: 'U')
      }.not_to change { species.reload.updated_at }
    end
  end

  # Names whose authorship derives from the citing name (#5213)
  context 'author dependants' do
    include_context 'author dependants'

    context 'author string changed' do
      before { Source.find(source.id).update!(author: 'Smyth, J.') }

      specify 'Combination' do
        expect(combination.reload.cached_author_year).to eq('Smyth, 1900')
        expect(combination.cached_author).to eq('Smyth')
      end

      specify 'misspelling' do
        expect(misspelling.reload.cached_author_year).to eq('Smyth, 1900')
        expect(misspelling.cached_author).to eq('Smyth')
      end

      specify 'misapplication' do
        expect(misapplication.reload.cached_author_year).to eq('Jones, 2000 non Smyth, 1900')
        expect(misapplication.cached_author).to eq('Jones non Smyth')
      end
    end

    context 'year changed' do
      before { Source.find(source.id).update!(year: 1901) }

      specify 'Combination matches #set_cached' do
        v = author_values(combination)
        expect(calculated_author_values(combination)).to eq(v)
      end

      specify 'misspelling matches #set_cached' do
        v = author_values(misspelling)
        expect(calculated_author_values(misspelling)).to eq(v)
      end

      specify 'misapplication matches #set_cached' do
        v = author_values(misapplication)
        expect(calculated_author_values(misapplication)).to eq(v)
      end
    end
  end
end
