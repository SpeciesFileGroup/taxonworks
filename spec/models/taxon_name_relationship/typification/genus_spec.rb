require 'rails_helper'

describe TaxonNameRelationship::Typification::Genus, type: :model, group: [:nomenclature] do
  include_context 'iczn relationship hierarchy'

  specify 'has only one type relationship' do
    s  = FactoryBot.create(:relationship_species, parent: genus)
    r1 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s, object_taxon_name: genus, type: 'TaxonNameRelationship::Typification::Genus')
    expect(r1.valid?).to be_truthy
    expect(r1.errors.include?(:object_taxon_name_id)).to be_falsey
    r2 = FactoryBot.build_stubbed(:taxon_name_relationship, subject_taxon_name: s, object_taxon_name: genus, type: 'TaxonNameRelationship::Typification::Genus::Original')
    r2.valid?
    expect(r2.errors.include?(:object_taxon_name_id)).to be_truthy
  end

  specify 'has only one type relationship (new record)' do
    s  = FactoryBot.create(:relationship_species, parent: genus)
    FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s, object_taxon_name: genus, type: 'TaxonNameRelationship::Typification::Genus')
    r2 = FactoryBot.build(:taxon_name_relationship, subject_taxon_name: s, object_taxon_name: genus, type: 'TaxonNameRelationship::Typification::Genus::Original')
    r2.valid?
    expect(r2.errors.include?(:object_taxon_name_id)).to be_truthy
  end

end
