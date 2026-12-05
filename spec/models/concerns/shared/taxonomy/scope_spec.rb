require 'rails_helper'

describe Shared::Taxonomy::Scope, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
  let(:genus2) { Protonym.create!(name: 'Cus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
  let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:species2) { Protonym.create!(name: 'dus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:subspecies) { Protonym.create!(name: 'eus', rank_class: Ranks.lookup(:iczn, :subspecies), parent: species) }

  def scope_for(*names, **opts)
    Shared::Taxonomy::Scope.new(taxon_name_ids: names.collect(&:id), **opts)
  end

  specify 'includes the seeds' do
    expect(scope_for(species).taxon_name_ids).to include(species.id)
  end

  specify 'is empty without seeds' do
    expect(Shared::Taxonomy::Scope.new.to_i).to eq(0)
  end

  context ':descendant edges' do
    specify 'genus-group names reach all descendants' do
      subspecies
      species2
      expect(scope_for(genus).taxon_name_ids).to include(species.id, species2.id, subspecies.id)
    end

    specify 'species-group names reach descendants' do
      subspecies
      expect(scope_for(species).taxon_name_ids).to include(subspecies.id)
    end

    specify 'family-group names do not reach descendants' do
      species
      expect(scope_for(family).taxon_name_ids).not_to include(genus.id, species.id)
    end

    specify 'does not reach ancestors or siblings' do
      species2
      expect(scope_for(species).taxon_name_ids).not_to include(genus.id, species2.id)
    end
  end

  context ':composes edges' do
    specify 'original combination subject reaches object' do
      s = Protonym.create!(name: 'fus', rank_class: Ranks.lookup(:iczn, :species), parent: genus2)
      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: genus, object_taxon_name: s)
      expect(scope_for(genus).taxon_name_ids).to include(s.id)
    end

    specify 'original combination object does not reach subject' do
      s = Protonym.create!(name: 'fus', rank_class: Ranks.lookup(:iczn, :species), parent: genus2)
      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: genus, object_taxon_name: s)
      expect(scope_for(s).taxon_name_ids).not_to include(genus.id)
    end

    specify 'combination protonyms reach the combination' do
      c = Combination.create!(genus: genus2, species:)
      expect(scope_for(genus2).taxon_name_ids).to include(c.id)
      expect(scope_for(species).taxon_name_ids).to include(c.id)
    end
  end

  context ':status and :valid edges' do
    let!(:synonym) { Protonym.create!(name: 'gus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
    let!(:junior) { Protonym.create!(name: 'hus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }

    before do
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: synonym, object_taxon_name: species)
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: junior, object_taxon_name: synonym)
    end

    specify 'the valid name reaches synonyms, transitively' do
      expect(scope_for(species).taxon_name_ids).to include(synonym.id, junior.id)
    end

    specify 'a synonym does not reach its valid name' do
      expect(scope_for(junior).taxon_name_ids).not_to include(species.id)
    end
  end

  specify 'terminates on cycles' do
    a = Protonym.create!(name: 'ius', rank_class: Ranks.lookup(:iczn, :species), parent: genus)
    b = Protonym.create!(name: 'jus', rank_class: Ranks.lookup(:iczn, :species), parent: genus)
    TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: a, object_taxon_name: b)
    TaxonNameRelationship::Iczn::Invalidating::Homonym.create!(subject_taxon_name: b, object_taxon_name: a)
    expect(scope_for(a).taxon_name_ids).to include(a.id, b.id)
  end

  context 'limits' do
    before { [species, species2, subspecies] }

    specify 'max_nodes truncates' do
      s = scope_for(genus, max_nodes: 2)
      expect(s.truncated?).to be true
      expect(s.to_i).to eq(2)
    end

    specify 'not truncated by default' do
      expect(scope_for(genus).truncated?).to be false
    end
  end

  specify '#counts by type' do
    c = Combination.create!(genus: genus2, species:)
    expect(scope_for(species).counts).to include(protonym: 1, combination: 1, total: 2)
  end

  specify 'query count grows with depth, not width' do
    (1..15).each { |i| Protonym.create!(name: "sp#{('a'..'z').to_a[i]}us", rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
    s = scope_for(genus)
    r = SqlQueryCounter.count { s.taxon_name_ids }
    # 4 queries per level; levels: genus, species (no further edges)
    expect(r[:select]).to be <= 4 * (s.levels.size + 1)
  end

  context 'set operations' do
    specify '#| and #&' do
      species2
      a = scope_for(species)
      b = scope_for(species2)
      expect((a | b).taxon_name_ids).to contain_exactly(species.id, species2.id)
      expect((a & b).to_i).to eq(0)
    end

    specify '.union' do
      expect(Shared::Taxonomy::Scope.union(scope_for(species), scope_for(species2)).to_i).to eq(2)
    end
  end
end
