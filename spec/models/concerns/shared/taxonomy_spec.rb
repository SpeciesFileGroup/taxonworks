require 'rails_helper'

describe Shared::Taxonomy, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
  let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:species2) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:source) { FactoryBot.create(:valid_source_bibtex) }
  let(:person) { FactoryBot.create(:valid_person) }

  let(:relationship) do
    TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species2, object_taxon_name: species)
  end

  let(:classification) { TaxonNameClassification::Iczn::Fossil.create!(taxon_name: species) }

  context '#taxonomy_seed_taxon_name_ids' do
    specify 'TaxonName' do
      expect(species.taxonomy_seed_taxon_name_ids).to eq([species.id])
    end

    specify 'TaxonName, new record' do
      expect(Protonym.new.taxonomy_seed_taxon_name_ids).to eq([])
    end

    specify 'TaxonNameRelationship' do
      expect(relationship.taxonomy_seed_taxon_name_ids).to contain_exactly(species.id, species2.id)
    end

    specify 'TaxonNameClassification' do
      expect(classification.taxonomy_seed_taxon_name_ids).to eq([species.id])
    end

    specify 'Citation on a TaxonName' do
      c = Citation.create!(citation_object: species, source:)
      expect(c.taxonomy_seed_taxon_name_ids).to eq([species.id])
    end

    specify 'Citation on a TaxonNameRelationship' do
      c = Citation.create!(citation_object: relationship, source:)
      expect(c.taxonomy_seed_taxon_name_ids).to contain_exactly(species.id, species2.id)
    end

    specify 'Citation on something else' do
      o = FactoryBot.create(:valid_otu)
      c = Citation.create!(citation_object: o, source:)
      expect(c.taxonomy_seed_taxon_name_ids).to eq([])
    end

    specify 'Source' do
      Citation.create!(citation_object: species, source:)
      Citation.create!(citation_object: relationship, source:)
      Citation.create!(citation_object: classification, source:)
      expect(source.taxonomy_seed_taxon_name_ids).to contain_exactly(species.id, species2.id)
    end

    specify 'TaxonNameAuthor role' do
      species.taxon_name_authors << person
      expect(species.taxon_name_author_roles.first.taxonomy_seed_taxon_name_ids).to eq([species.id])
    end

    specify 'Person, through TaxonNameAuthor and SourceAuthor roles' do
      species.taxon_name_authors << person
      s = FactoryBot.create(:valid_source_bibtex)
      s.authors << person
      Citation.create!(citation_object: species2, source: s)
      expect(person.taxonomy_seed_taxon_name_ids).to contain_exactly(species.id, species2.id)
    end
  end

  context '#taxonomy_scope' do
    specify 'reaches beyond seeds' do
      species
      expect(genus.taxonomy_scope.taxon_name_ids).to include(genus.id, species.id)
    end

    specify 'is memoized' do
      expect(genus.taxonomy_scope).to equal(genus.taxonomy_scope)
    end

    specify 'reset' do
      s = genus.taxonomy_scope
      expect(genus.taxonomy_scope(true)).not_to equal(s)
    end
  end

  context '#taxonomy_impact' do
    before { [species, species2] }

    specify 'counts the scope' do
      expect(genus.taxonomy_impact).to eq(3)
    end

    specify 'cache: true', :solid_cache do
      Rails.cache.delete(genus.taxonomy_impact_cache_key)
      expect(genus.taxonomy_impact(cache: true)).to eq(3)
      expect(Rails.cache.read(genus.taxonomy_impact_cache_key)).to eq(3)
    end
  end

  specify '.taxonomy_scope_for' do
    expect(TaxonName.taxonomy_scope_for([species, species2]).taxon_name_ids).to contain_exactly(species.id, species2.id)
  end
end
