require 'rails_helper'

# TaxonName authorship drawn from a Source reads the persisted
# Source::Bibtex#cached_author_string rather than recomputing
# Source#authority_name (#5213). Only Source::Bibtex can be a TaxonName's
# original source.
describe TaxonName, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }

  context 'Source::Bibtex' do
    let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J. and Jones, K.', year: 1900) }
    let!(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus, origin_citation_attributes: {source:}) }

    specify 'cached_author_string is #authority_name' do
      expect(source.reload.cached_author_string).to eq(source.authority_name)
    end

    specify '#author_string' do
      expect(TaxonName.find(species.id).author_string).to eq('Smith & Jones')
    end

    specify '#author_string reads cached_author_string' do
      source.update_columns(cached_author_string: 'Cached')
      expect(TaxonName.find(species.id).author_string).to eq('Cached')
    end

    specify '#author_string (store) reads cached_author_string' do
      source.update_columns(cached_author_string: 'Cached')
      t = TaxonName.find(species.id)
      store = Shared::Taxonomy::Store.new([t])
      expect(store.names[t.id].author_string).to eq('Cached')
    ensure
      store&.release
    end

    specify '#author_string issues no queries once the source is loaded' do
      t = TaxonName.find(species.id)
      t.source
      t.taxon_name_authors.load
      expect(SqlQueryCounter.count { t.author_string }[:total]).to eq(0)
    end
  end

end
