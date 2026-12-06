require 'rails_helper'

# A single name's #set_cached reads its data through a Shared::Taxonomy::Store
# for that name alone (#5213).
describe TaxonName, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
  let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1901) }

  before do
    Citation.create!(citation_object: species, source:, is_original: true)
    TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: genus, object_taxon_name: species)
  end

  specify 'a store is attached while values are built' do
    t = TaxonName.find(species.id)
    attached = nil
    allow(t).to receive(:get_full_name).and_wrap_original { |m, *a| attached = t.taxonomy_store; m.call(*a) }
    t.send(:set_cached)
    expect(attached).to be_a(Shared::Taxonomy::Store)
  end

  specify 'the store is released' do
    t = TaxonName.find(species.id)
    t.send(:set_cached)
    expect(t.taxonomy_store).to be_nil
  end

  specify 'an attached store is used, not replaced' do
    t = TaxonName.find(species.id)
    store = Shared::Taxonomy::Store.new([t])
    t.send(:set_cached)
    expect(t.taxonomy_store).to equal(store)
  ensure
    store&.release
  end

  specify 'values are unchanged' do
    v = TaxonName.find(species.id).attributes
    TaxonName.find(species.id).send(:set_cached)
    expect(TaxonName.find(species.id).attributes).to eq(v)
  end

  specify 'query budget' do
    t = TaxonName.find(species.id)
    t.taxonomy_rebuilding = true # no cascades
    expect(SqlQueryCounter.count { t.send(:set_cached) }[:total]).to be <= 20
  end
end
