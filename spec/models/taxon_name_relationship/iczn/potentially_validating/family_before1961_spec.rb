require 'rails_helper'

describe TaxonNameRelationship::Iczn::PotentiallyValidating::FamilyBefore1961, type: :model, group: [:nomenclature] do

  let(:f1) { FactoryBot.create(:relationship_family, year_of_publication: 1900) }
  let(:f2) { FactoryBot.create(:relationship_family, year_of_publication: 1950, parent: f1.parent) }

  specify 'the replaced family takes the nomenclature date of the replacement' do
    r = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: f2, object_taxon_name: f1, type: 'TaxonNameRelationship::Iczn::PotentiallyValidating::FamilyBefore1961')
    expect(f2.nomenclature_date.year).to eq(1900)
  end
end
