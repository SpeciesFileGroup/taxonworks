require 'rails_helper'

describe TaxonNameRelationship::SourceClassifiedAs, type: :model, group: [:nomenclature] do
  include_context 'iczn relationship hierarchy'

  let(:g1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
  let(:g2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
  let(:s1) { FactoryBot.create(:relationship_species, name: 'aus', parent: g1) }
  let(:s2) { FactoryBot.create(:relationship_species, name: 'bus', parent: g2) }

  specify 'for cached_classified_as' do
    r2 = FactoryBot.build(:taxon_name_relationship, subject_taxon_name: s1, object_taxon_name: family, type: 'TaxonNameRelationship::SourceClassifiedAs')
    r2.save!
    expect(s1.cached_classified_as).to eq('(as Erythroneuridae)')
  end

  # TODO: notice that alone they pass, we need a separate method for setting cached_classified_as, i.e. decouple it from original combination cache setting
  specify 'for cached_classified_as with original genus present' do
    s1.update(original_genus: g2)
    r2 = TaxonNameRelationship::SourceClassifiedAs.create!(subject_taxon_name: s1, object_taxon_name: family, type: 'TaxonNameRelationship::SourceClassifiedAs')
    expect(s1.cached_classified_as).to eq('(as Erythroneuridae)')
  end

end
