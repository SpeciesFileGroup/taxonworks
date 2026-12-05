require 'rails_helper'

describe Shared::Taxonomy::Batch, type: :model, group: [:nomenclature] do

  def cached_columns
    TaxonName.column_names.select { |c| c.start_with?('cached') } - ['cached_valid_taxon_name_id']
  end

  # Cached values keyed by name/rank, valid name referenced by name
  def snapshot
    names = TaxonName.where.not(name: 'Root').or(TaxonName.where(name: nil)).order(:id).to_a
    by_id = names.index_by(&:id)
    names.collect do |n|
      [n.type, n.name, n.rank_class.to_s] + cached_columns.collect { |c| v = n.send(c); v.respond_to?(:iso8601) ? v.iso8601 : v } +
        [by_id[n.cached_valid_taxon_name_id]&.cached]
    end
  end

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1900) }

  # Builds a small but tangled nomenclature
  def build_data
    family = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root)
    genus = Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family, verbatim_author: 'Say', year_of_publication: 1850)
    genus2 = Protonym.create!(name: 'Cus', rank_class: Ranks.lookup(:iczn, :genus), parent: family, verbatim_author: 'Say', year_of_publication: 1851)
    TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: genus)

    species = Protonym.create!(name: 'albus', masculine_name: 'albus', feminine_name: 'alba', neuter_name: 'album', rank_class: Ranks.lookup(:iczn, :species), parent: genus, verbatim_author: 'Fitch', year_of_publication: 1860)
    TaxonNameClassification::Latinized::PartOfSpeech::Adjective.create!(taxon_name: species)
    TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: genus2, object_taxon_name: species)
    TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: species, object_taxon_name: species)

    synonym = Protonym.create!(name: 'nigrus', rank_class: Ranks.lookup(:iczn, :species), parent: genus, year_of_publication: 1870)
    Citation.create!(citation_object: synonym, source:, is_original: true)
    TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: synonym, object_taxon_name: species)

    subspecies = Protonym.create!(name: 'rubrus', rank_class: Ranks.lookup(:iczn, :subspecies), parent: species, verbatim_author: 'Say', year_of_publication: 1880)
    TaxonNameClassification::Iczn::Fossil.create!(taxon_name: subspecies)

    genus3 = Protonym.create!(name: 'Dus', rank_class: Ranks.lookup(:iczn, :genus), parent: family, verbatim_author: 'Say', year_of_publication: 1852)
    TaxonNameClassification::Latinized::Gender::Neuter.create!(taxon_name: genus3)
    Combination.create!(genus: genus3, species:)

    genus.update!(name: 'Bus')
  end

  # The incremental path can leave values stale. E.g. adding an original
  # Citation updates cached_author_year but not cached_author (see
  # Citation#update_related_cached_values). The oracle is therefore the
  # incremental build followed by #set_cached on every name, i.e. what the
  # getters calculate.
  specify 'builds the same cached values as the incremental path followed by #set_cached' do
    build_data
    2.times { TaxonName.order(:id).each { |n| n.send(:set_cached) } }
    expected = snapshot

    # Remove everything but Root, the next build is in fresh rows
    TaxonNameRelationship.delete_all
    TaxonNameClassification.delete_all
    Citation.delete_all
    TaxonNameHierarchy.where.not(descendant_id: root.id).delete_all
    TaxonName.where.not(id: root.id).delete_all

    Shared::Taxonomy::Batch.run { build_data }

    expect(snapshot).to eq(expected)
  end

  specify 'documents incremental staleness: original Citation does not refresh cached_author' do
    build_data
    expect(TaxonName.find_by(name: 'nigrus').cached_author).to eq('1870')
  end

  specify 'defers cascades inside the block' do
    genus = Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root)
    species = Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus)

    Shared::Taxonomy::Batch.run do
      genus.update!(name: 'Cus')
      expect(species.reload.cached).to eq('Aus bus')
    end

    expect(species.reload.cached).to eq('Cus bus')
  end

  specify 'collects seeds from triggering classes' do
    genus = Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root)
    species = Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus)

    seeds = nil
    Shared::Taxonomy::Batch.run do |batch|
      TaxonNameClassification::Iczn::Fossil.create!(taxon_name: species)
      seeds = batch.seed_ids.dup
    end

    expect(seeds).to include(species.id)
  end

  specify '.active?' do
    expect(Shared::Taxonomy::Batch.active?).to be false
    Shared::Taxonomy::Batch.run { expect(Shared::Taxonomy::Batch.active?).to be true }
    expect(Shared::Taxonomy::Batch.active?).to be false
  end

  specify 'nested blocks join the outermost' do
    genus = Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root)
    species = Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus)

    Shared::Taxonomy::Batch.run do
      Shared::Taxonomy::Batch.run { genus.update!(name: 'Cus') }
      expect(species.reload.cached).to eq('Aus bus')
    end

    expect(species.reload.cached).to eq('Cus bus')
  end

  specify 'is inactive after an exception, and does not rebuild' do
    expect {
      Shared::Taxonomy::Batch.run { raise ArgumentError }
    }.to raise_error(ArgumentError)
    expect(Shared::Taxonomy::Batch.active?).to be false
  end

  specify 'async: true enqueues a rebuild job', :active_job do
    genus = Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root)
    ActiveJob::Base.queue_adapter = :test
    expect {
      Shared::Taxonomy::Batch.run(async: true) { genus.update!(name: 'Cus') }
    }.to have_enqueued_job(TaxonomyRebuildJob)
  end
end
