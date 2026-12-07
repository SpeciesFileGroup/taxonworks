require 'rails_helper'

describe TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling, type: :model, group: [:nomenclature] do
  include_context 'iczn relationship hierarchy'

  let(:g1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
  let(:g2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
  let(:s1) { FactoryBot.create(:relationship_species, name: 'aus', parent: g1) }
  let(:s2) { FactoryBot.create(:relationship_species, name: 'bus', parent: g2) }

  specify 'create misspelling relationship' do
    r3 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s1, object_taxon_name: s2,
                           type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling')
    expect(s1.cached_misspelling).to be_truthy
    expect(s1.cached).to eq('Aus aus [sic]')
    expect(s1.cached_html).to eq('<i>Aus aus</i> [sic]')
  end

  specify 'destroy one of multiple misspelling relationships retains cached_misspelling' do
    s3 = FactoryBot.create(:relationship_species, name: 'cus', parent: g1)
    r3 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s1, object_taxon_name: s2,
                           type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling')
    r4 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s1, object_taxon_name: s3,
                           type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling')
    s1.reload
    expect(s1.cached_misspelling).to be_truthy
    r3.destroy!
    s1.reload
    expect(s1.cached_misspelling).to be_truthy
  end

  specify 'destroy misspelling relationship clears cached_misspelling' do
    r3 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s1, object_taxon_name: s2,
                           type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling')
    s1.reload
    expect(s1.cached_misspelling).to be_truthy
    r3.destroy!
    s1.reload
    expect(s1.cached_misspelling).to be_falsey
  end

  specify 'fixing synonym linked to another synonym' do
    r3 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: s1, object_taxon_name: s2,
                           type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling')
    r3.soft_validate(only_sets: :synonym_linked_to_valid_name)
    expect(r3.soft_validations.messages_on(:subject_taxon_name_id).size).to eq(1)
    r3.fix_soft_validations
    r3.save!
    expect(s1.cached_misspelling).to be_truthy
    expect(s1.cached).to eq('Bus aus [sic]')
    expect(s1.cached_html).to eq('<i>Bus aus</i> [sic]')
  end

  context 'author of the misspelling' do
    include_context 'author dependants'

    specify 'is set from the misspelled name when the relationship is created' do
      expect(misspelling.reload.cached_author_year).to eq('Smith, 1900')
      expect(misspelling.cached_author).to eq('Smith')
    end

    specify 'follows the misspelled name' do
      Protonym.find(species.id).update!(verbatim_author: 'Black')
      expect(misspelling.reload.cached_author_year).to eq('Black, 1900')
      expect(misspelling.cached_author).to eq('Black')
    end
  end
end
