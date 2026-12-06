require 'rails_helper'

describe TaxonName, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:source) { FactoryBot.create(:valid_source, year: 1927, author: 'Ivanov & Petrov') }
  let(:person) { Person.create(last_name: 'Smith') }

  context 'assigning year to authorship string' do
    let!(:species) { Protonym.create(name: 'aus', parent: root, rank_class: Ranks.lookup(:iczn, :species), source: source) }

    specify 'year comes from source' do
      expect(species.cached_author_year).to match('1927')
    end

    context 'with taxon name author roles' do
      before {  species.taxon_name_authors << person }

      #specify 'check a role is created' do
      #  expect(species.roles.count).to eq(1)
      #end

      specify 'year still comes from source' do
        expect(species.cached_author_year).to match('1927')
      end
    end

    context 'using update' do
      before {  species.update(roles_attributes: [{person_id: person.id, type: 'TaxonNameAuthor'}]) }

      specify 'updates #cached_author_year' do
        expect(species.cached_author_year).to eq('Smith, 1927')
      end
    end

  end

  context 'icn' do
    let!(:genus) { Protonym.create(name: 'Aus', parent: root, rank_class: Ranks.lookup(:icn, :genus)) }
    let!(:species) { Protonym.create(name: 'aus', verbatim_author: 'Ivanov', parent: genus, rank_class: Ranks.lookup(:icn, :species), source: source) }
    let!(:genus1) { Protonym.create(name: 'Genus', parent_id: genus.parent_id, rank_class: Ranks.lookup(:icn, :genus)) }
    let!(:species1) { Protonym.create(name: 'aus', verbatim_author: 'Sidorov', parent: genus, rank_class: Ranks.lookup(:icn, :species)) }

    specify 'simple author' do
      expect(species.cached_author_year).to eq('Ivanov')
    end

    specify 'original combination' do
      species.original_genus = genus
      species.original_species = species
      species.save
      expect(species.cached_author_year).to eq('Ivanov')
    end

    specify 'subsequent combination' do
      species.original_genus = genus1
      species.original_species = species
      c = Combination.create(genus_id: genus.id, species_id: species.id, verbatim_author: 'Petrov')
      TaxonNameRelationship::CurrentCombination.create(subject_taxon_name: c, object_taxon_name: species)
      species.save
      expect(species.cached_author_year).to eq('(Ivanov) Petrov')
      TaxonNameRelationship::Icn::Unaccepting::OriginallyInvalid.create(subject_taxon_name: species1, object_taxon_name: species)
      species.save
      expect(species.cached_author_year).to eq('(Sidorov ex Ivanov) Petrov')
    end
  end

  context 'ICN hierarchy' do
    include_context 'icn hierarchy'

    specify 'variety cached_author_year' do
      expect(icn_variety.cached_author_year).to eq('McAtee')
    end

    specify 'variety with a basionym saves' do
      variety = icn_variety
      basionym = FactoryBot.create(:icn_variety, name: 'basionym', parent_id: variety.ancestor_at_rank('species').id,  verbatim_author: 'Linnaeus')
      r = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: basionym, object_taxon_name: variety, type: 'TaxonNameRelationship::Icn::Unaccepting::Synonym::Homotypic::Basionym')
      variety.reload
      expect(variety.save).to be_truthy
      #expect(variety.cached_author_year).to eq('(Linnaeus) McAtee')
    end
  end

  specify 'ICN author' do
    t = FactoryBot.create(:icn_kingdom, verbatim_author: '(Seub.) Lowden')
    expect(t.original_author_year).to eq('Seub.')
  end

  context '#author_string' do
    let(:taxon_name) { TaxonName.new }

    specify 'verbatim_author absent; source with a single author' do
      source = FactoryBot.create(:src_dmitriev)
      taxon_name.source = source
      expect(taxon_name.year_integer).to eq(1940)
      expect(taxon_name.author_string).to eq('Dmitriev')
      source.destroy
    end

    specify 'verbatim_author absent; source with a multiple authors' do
      source = FactoryBot.create(:src_mult_authors)
      taxon_name.source = source
      expect(taxon_name.author_string).to eq('Thomas, Fowler & Hunt')
      source.destroy
    end

    specify 'verbatim_author present' do
      taxon_name.verbatim_author = 'Linnaeus'
      taxon_name.year_of_publication = 1999
      expect(taxon_name.year_integer).to eq(1999)
      expect(taxon_name.author_string).to eq('Linnaeus')
    end
  end

  context 'author roles' do

    let(:protonym) { Protonym.new }

    let(:source) { FactoryBot.create(:valid_source_bibtex, year: 1940, author: 'Dmitriev, D.')   }

    let(:p1) { Person.create!(last_name: 'Smith') }
    let(:p2) { Person.create!(last_name: 'Jones') }
    let(:p3) { Person.create!(last_name: 'Herbert') }

    specify '#author_string of root' do
      expect(root.author_string).to eq(nil)
    end

    context 'by nested attributes' do
      let(:name) {
        Protonym.create!(
          name: 'aus',
          parent: root,
          rank_class: Ranks.lookup(:iczn, :species),
          taxon_name_author_roles_attributes: [
            {person_id: p1.id},
            {person: p2},
            {person_id: p3.id}])}

      specify '#author_string' do
        expect(name.author_string).to eq('Smith, Jones & Herbert')
      end
    end

    context 'updating roles' do
      let(:name) {
        Protonym.create!(
          name: 'aus',
          parent: root,
          rank_class: Ranks.lookup(:iczn, :species),
          taxon_name_author_roles_attributes: [
            {person_id: p1.id}])}
      let(:first_role_id) {name.taxon_name_author_roles.first.id }

      specify '#author_string 1' do
        name.update(taxon_name_author_roles_attributes: [{_destroy: true, id: first_role_id}, {person: p2}])
        expect(name.author_string).to eq('Jones')
      end

      specify '#author_string 2' do
        name.update(roles_attributes: [{_destroy: true, id: first_role_id}, {type: 'TaxonNameAuthor', person: p2}])
        expect(name.author_string).to eq('Jones')
      end
    end

  end

  context 'source authority (cached_author_string, #5213)' do
    # Only Source::Bibtex can be a TaxonName's original source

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

  context 'icn, species author' do

    let!(:root1) { FactoryBot.create(:root_taxon_name) }
    let!(:genus1) { Protonym.create(name: 'Aus', rank_class: Ranks.lookup(:icn, :genus), parent: root1) }
    let!(:species1) { Protonym.create(name: 'ivanovi', rank_class: Ranks.lookup(:icn, :species), parent: genus1) }
    let!(:original_genus) { TaxonNameRelationship.create(subject_taxon_name: genus1, object_taxon_name: species1, type: 'TaxonNameRelationship::OriginalCombination::OriginalGenus')}
    let!(:original_species) { TaxonNameRelationship.create(subject_taxon_name: species1, object_taxon_name: species1, type: 'TaxonNameRelationship::OriginalCombination::OriginalSpecies')}
    let(:source1) { FactoryBot.create(:valid_source_bibtex, title: 'article 1', year: 1900, author: 'Ivanov, I.I.')}
    let(:person1) { Person.create(last_name: 'Ivanoff', first_name: 'Ivan I.') }

    specify 'species author string' do
      species1.verbatim_author = 'Ivanov'
      species1.save
      expect(species1.cached_author_year).to eq('Ivanov')
    end

    specify 'species author source' do
      species1.source = source1
      species1.save
      expect(species1.cached_author_year).to eq('Ivanov')
    end

    specify 'species author source role' do
      role1 = Role.create(person: person1, role_object: source1, type: 'SourceAuthor')
      species1.source = source1
      species1.save
      expect(species1.cached_author_year).to eq('Ivanoff')
    end

    specify 'species author taxon_name role' do
      role1 = Role.create(person: person1, role_object: species1, type: 'TaxonNameAuthor')
      species1.source = source1
      species1.save
      expect(species1.cached_author_year).to eq('Ivanoff')
    end

  end
end
