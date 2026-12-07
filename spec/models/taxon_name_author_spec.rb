require 'rails_helper'

# TaxonNameAuthor roles set a TaxonName's author, and with it the author of
# the names whose authorship derives from it (#5213).
describe TaxonNameAuthor, type: :model, group: [:nomenclature] do
  include_context 'author dependants'

  let(:brown) { Person::Vetted.create!(last_name: 'Brown', first_name: 'A.') }

  context 'role created' do
    before { TaxonNameAuthor.create!(role_object: species, person: brown) }

    specify 'the name' do
      expect(species.reload.cached_author_year).to eq('Brown, 1900')
      expect(species.cached_author).to eq('Brown')
    end

    specify 'Combination' do
      expect(combination.reload.cached_author_year).to eq('Brown, 1900')
      expect(combination.cached_author).to eq('Brown')
    end

    specify 'misspelling' do
      expect(misspelling.reload.cached_author_year).to eq('Brown, 1900')
      expect(misspelling.cached_author).to eq('Brown')
    end

    specify 'misapplication' do
      expect(misapplication.reload.cached_author_year).to eq('Jones, 2000 non Brown, 1900')
      expect(misapplication.cached_author).to eq('Jones non Brown')
    end
  end

  context 'role destroyed' do
    let!(:role) { TaxonNameAuthor.create!(role_object: species, person: brown) }

    before { TaxonNameAuthor.find(role.id).destroy! }

    specify 'Combination returns to the source author' do
      expect(combination.reload.cached_author_year).to eq('Smith, 1900')
      expect(combination.cached_author).to eq('Smith')
    end

    specify 'misapplication matches #set_cached' do
      v = author_values(misapplication)
      expect(calculated_author_values(misapplication)).to eq(v)
    end
  end

  context 'person renamed' do
    before do
      TaxonNameAuthor.create!(role_object: species, person: brown)
      Person.find(brown.id).update!(last_name: 'Browne')
    end

    specify 'Combination' do
      expect(combination.reload.cached_author_year).to eq('Browne, 1900')
    end

    specify 'misspelling matches #set_cached' do
      v = author_values(misspelling)
      expect(calculated_author_values(misspelling)).to eq(v)
    end
  end
end
