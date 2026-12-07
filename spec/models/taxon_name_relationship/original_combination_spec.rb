require 'rails_helper'

describe TaxonNameRelationship::OriginalCombination, type: :model, group: [:nomenclature]  do
  specify '.order_index' do
    genus_index = TaxonNameRelationship::OriginalCombination::OriginalGenus.order_index
    subgenus_index = TaxonNameRelationship::OriginalCombination::OriginalSubgenus.order_index
    expect(genus_index < subgenus_index).to be_truthy
  end

  context 'OriginalGenus' do
    let(:root) { FactoryBot.create(:root_taxon_name) }
    let(:family) { FactoryBot.create(:relationship_family, name: 'Aidae', parent: root) }
    let(:genus) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
    let(:other_genus) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
    let(:species) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus) }

    specify 'assign an original description genus' do
      expect(species.original_genus = other_genus).to be_truthy
      expect(species.save).to be_truthy
      expect(species.original_genus_relationship.class).to eq(TaxonNameRelationship::OriginalCombination::OriginalGenus)
      expect(species.original_genus_relationship.subject_taxon_name).to eq(other_genus)
      expect(species.original_genus_relationship.object_taxon_name).to eq(species)
    end

    specify 'has only one original genus' do
      g  = FactoryBot.create(:relationship_genus, parent: family)
      s  = FactoryBot.create(:relationship_species, parent: g)
      r1 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: g, object_taxon_name: s, type: 'TaxonNameRelationship::OriginalCombination::OriginalGenus')
      expect(r1.valid?).to be_truthy
      expect(r1.errors.include?(:object_taxon_name_id)).to be_falsey
      r2 = FactoryBot.build_stubbed(:taxon_name_relationship, subject_taxon_name: genus, object_taxon_name: s, type: 'TaxonNameRelationship::OriginalCombination::OriginalGenus')
      r2.valid?
      expect(r2.errors.include?(:object_taxon_name_id)).to be_truthy
    end
  end
end
