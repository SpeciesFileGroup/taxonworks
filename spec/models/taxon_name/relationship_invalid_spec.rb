require 'rails_helper'

# Without a Shared::Taxonomy::Store (#5213)
describe TaxonName, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
  let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:species2) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:species3) { Protonym.create!(name: 'dus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }

  let(:source1) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1901) }
  let(:source2) { Source::Bibtex.create!(bibtex_type: 'article', title: 'U', author: 'Smith, J.', year: 1950) }

  context 'with invalidating relationships' do
    let!(:r1) { TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species, object_taxon_name: species2) }
    let!(:r2) { TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species, object_taxon_name: species3) }

    before do
      Citation.create!(citation_object: r1, source: source1)
      Citation.create!(citation_object: r2, source: source2)
    end

    specify '#first_possible_invalid_taxan_name_relationship is the youngest' do
      expect(TaxonName.find(species.id).first_possible_invalid_taxan_name_relationship).to eq(r2)
    end

    specify '#first_possible_invalid_taxan_name_relationship, one query' do
      t = TaxonName.find(species.id)
      expect(SqlQueryCounter.count { t.first_possible_invalid_taxan_name_relationship }[:total]).to eq(1)
    end

    specify '#relationship_invalid?' do
      expect(TaxonName.find(species.id).relationship_invalid?).to be true
    end

    specify '#relationship_invalid?, one query' do
      t = TaxonName.find(species.id)
      expect(SqlQueryCounter.count { t.relationship_invalid? }[:total]).to eq(1)
    end
  end

  specify '#relationship_invalid? refreshes a loaded association' do
    t = TaxonName.find(species.id)
    t.taxon_name_relationships.load
    TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species, object_taxon_name: species2)
    t.relationship_invalid?
    expect(t.taxon_name_relationships.size).to eq(1)
  end

  specify '#relationship_invalid? without relationships' do
    expect(TaxonName.find(species.id).relationship_invalid?).to be false
  end
end
