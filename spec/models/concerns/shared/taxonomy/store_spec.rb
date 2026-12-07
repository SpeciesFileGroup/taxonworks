require 'rails_helper'

describe Shared::Taxonomy::Store, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
  let(:original_genus) { Protonym.create!(name: 'Cus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
  let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1901) }

  before do
    TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: original_genus, object_taxon_name: species)
    TaxonNameClassification::Iczn::Fossil.create!(taxon_name: species)
    Citation.create!(citation_object: species, source:, is_original: true)
  end

  let(:loaded_species) { TaxonName.find(species.id) }
  let!(:store) { Shared::Taxonomy::Store.new([loaded_species]) }

  specify 'registers the names it is given' do
    expect(store.names[species.id]).to equal(loaded_species)
    expect(loaded_species.taxonomy_store).to equal(store)
  end

  specify 'given names are complete' do
    expect(store.complete?(species.id)).to be true
  end

  specify 'ancestors are registered but not complete' do
    expect(store.names[genus.id]).to be_truthy
    expect(store.complete?(genus.id)).to be false
  end

  specify '#self_and_ancestors matches the database' do
    expect(store.self_and_ancestors(species.id).collect(&:id)).to contain_exactly(*species.self_and_ancestors.pluck(:id))
  end

  specify '#relationships_as_object' do
    expect(store.relationships_as_object(species.id).collect(&:type)).to include('TaxonNameRelationship::OriginalCombination::OriginalGenus')
  end

  specify 'relationship ends are store instances' do
    r = store.relationships_as_object(species.id).first
    expect(r.object_taxon_name).to equal(loaded_species)
  end

  specify '#classification_types' do
    expect(store.classification_types(species.id)).to eq(['TaxonNameClassification::Iczn::Fossil'])
  end

  specify '#original_source_nomenclature_date' do
    expect(store.original_source_nomenclature_date(species.id)).to eq(species.source_nomenclature_date)
  end

  context 'proxied getters agree with the database' do
    let(:fresh) { TaxonName.find(species.id) }

    specify 'without queries' do
      loaded_species # loaded
      r = SqlQueryCounter.count do
        loaded_species.is_fossil?
        loaded_species.not_binominal?
        loaded_species.original_genus
        loaded_species.ancestor_at_rank('genus')
      end
      expect(r[:select]).to eq(0)
    end

    specify '#is_fossil?' do
      expect(loaded_species.is_fossil?).to eq(fresh.is_fossil?)
    end

    specify '#original_genus' do
      expect(loaded_species.original_genus).to eq(fresh.original_genus)
    end

    specify '#ancestor_at_rank' do
      expect(loaded_species.ancestor_at_rank('family')).to eq(fresh.ancestor_at_rank('family'))
    end

    specify '#get_full_name' do
      expect(loaded_species.get_full_name).to eq(fresh.get_full_name)
    end

    specify '#get_full_name_html' do
      expect(loaded_species.get_full_name_html('Aus bus')).to eq(fresh.get_full_name_html('Aus bus'))
    end

    specify '#get_author_and_year' do
      expect(loaded_species.get_author_and_year).to eq(fresh.get_author_and_year)
    end

    specify '#nomenclature_date' do
      expect(loaded_species.nomenclature_date).to eq(fresh.nomenclature_date)
    end
  end

  specify '#release detaches' do
    store.release
    expect(loaded_species.taxonomy_store).to be_nil
  end

  specify '#release resets taxon_name_relationships' do
    loaded_species.taxon_name_relationships.load
    store.release
    expect(loaded_species.taxon_name_relationships.loaded?).to be false
  end

  context 'descendants: false' do
    let(:loaded_genus) { TaxonName.find(genus.id) }
    let(:genus_store) { Shared::Taxonomy::Store.new([loaded_genus], descendants: false) }

    after { genus_store.release }

    specify 'does not load descendants' do
      species
      expect(genus_store.descendants_loaded?).to be false
      expect(genus_store.names[species.id]).to be_nil
    end

    specify '#coordinated_name_candidates is unknown (nil)' do
      expect(genus_store.coordinated_name_candidates(genus.id, 'Genus', 'Aus')).to be_nil
    end

    specify 'by default descendants are loaded' do
      species
      expect(Shared::Taxonomy::Store.new([TaxonName.find(genus.id)]).descendants_loaded?).to be true
    end
  end

  context '#get_cached_classified_as' do
    let(:other_family) { Protonym.create!(name: 'Bidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }
    let(:other_family2) { Protonym.create!(name: 'Cidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }

    def classified_as(name)
      t = TaxonName.find(name.id)
      s = Shared::Taxonomy::Store.new([t])
      [t.get_cached_classified_as, SqlQueryCounter.count { t.get_cached_classified_as }[:total]]
    ensure
      s&.release
    end

    specify 'none, in memory' do
      expect(classified_as(genus)).to eq([nil, 0])
    end

    specify 'one, in memory' do
      TaxonNameRelationship::SourceClassifiedAs.create!(subject_taxon_name: genus, object_taxon_name: other_family)
      expect(classified_as(genus)).to eq(['(as Bidae)', 0])
    end

    specify 'more than one, matches the database' do
      TaxonNameRelationship::SourceClassifiedAs.create!(subject_taxon_name: genus, object_taxon_name: other_family)
      TaxonNameRelationship::SourceClassifiedAs.create!(subject_taxon_name: genus, object_taxon_name: other_family2)
      expect(classified_as(genus).first).to eq(TaxonName.find(genus.id).get_cached_classified_as)
    end
  end
end

