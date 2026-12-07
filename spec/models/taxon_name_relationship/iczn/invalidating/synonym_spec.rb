require 'rails_helper'

describe TaxonNameRelationship::Iczn::Invalidating::Synonym, type: :model, group: [:nomenclature] do
  include_context 'iczn relationship hierarchy'

  specify 'a more specific second synonym relationship for the subject is not a subject error' do
    s = FactoryBot.create(:relationship_species, parent: genus)
    r1 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s, object_taxon_name: species, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym')
    expect(r1.valid?).to be_truthy
    expect(r1.errors.include?(:subject_taxon_name_id)).to be_falsey
    r2 = FactoryBot.build_stubbed(:taxon_name_relationship, subject_taxon_name: s, object_taxon_name: species, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective')
    r2.valid?
    expect(r2.errors.include?(:subject_taxon_name_id)).to be_falsey
  end

  context 'assigned through a Protonym' do

    let(:family) { FactoryBot.create(:relationship_family, name: 'Aidae', parent: root) }
    let(:genus) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
    let(:other_genus) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
    let(:species) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus) }

    specify 'synonym has at most one valid name' do
      cus = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
      cus.iczn_set_as_subjective_synonym_of = genus
      expect(cus.save).to be_truthy
      cus.iczn_set_as_synonym_of = other_genus
      expect(cus.save).to be_truthy
      expect(cus.taxon_name_relationships.size).to be(1)
    end
  end

  context 'cached values' do

    let(:g1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
    let(:g2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
    let(:s1) { FactoryBot.create(:relationship_species, name: 'aus', parent: g1) }
    let(:s2) { FactoryBot.create(:relationship_species, name: 'bus', parent: g2) }

    specify 'for cached_valid_taxon_name_id' do
      r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(subject_taxon_name: g2, object_taxon_name: g1)
      g2.reload
      expect(g2.cached_valid_taxon_name_id).to eq(g1.id)
      expect(g2.cached_is_valid).to be_falsey
      r1.destroy!
      g2.reload
      expect(g2.cached_valid_taxon_name_id).to eq(g2.id)
      expect(g2.cached_is_valid).to be_truthy
    end

  end

end
