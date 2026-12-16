require 'rails_helper'

describe Otu, type: :model, group: :otu do

  let(:otu) { Otu.new }

  specify '#GRAPH_ENTRY_POINTS includes asserted_environments (radial/graph metadata badge)' do
    expect(Otu::GRAPH_ENTRY_POINTS).to include(:asserted_environments)
  end

  specify '#asserted_environments is queryable via a GRAPH_ENTRY_POINTS-listed association' do
    o = FactoryBot.create(:valid_otu)
    expect(o.asserted_environments.count).to eq(0)
  end

  after(:all) do
    TaxonNameRelationship.delete_all
    TaxonNameHierarchy.delete_all
  end

  context 'parent otu' do
    specify '#parent_otu_id 1, skip_ranks' do
      t0 = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
      t = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)
      t1 = Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: t)

      o0 = Otu.create!(taxon_name: t0)
      o1 = Otu.create!(taxon_name: t)
      o2 = Otu.create!(taxon_name: t1)
      expect(o2.parent_otu_id(skip_ranks: [t.rank_class.name])).to eq(o0.id)
    end

    specify '#parent_otu_id 1' do
      t0 = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
      t = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)
      t1 = Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: t)

      o0 = Otu.create!(taxon_name: t0)
      o1 = Otu.create!(taxon_name: t)
      o2 = Otu.create!(taxon_name: t1)
      expect(o2.parent_otu_id).to eq(o1.id) # test is good
    end

    specify '.parent_otu_ids 1' do
      t0 = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
      t = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)
      t1 = Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: t)

      o0 = Otu.create!(taxon_name: t0)
      o1 = Otu.create!(taxon_name: t)
      o2 = Otu.create!(taxon_name: t1)

      expect(Otu.parent_otu_ids(Otu.where(id: o2.id)).first.valid_ancestor_otu_ids).to eq( "#{o1.id},#{o0.id}")
    end

    specify '#parent_otu_id 2 (arbitrary split)' do
      t0 = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
      t = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)
      t1 = Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: t)

      o0 = Otu.create!(taxon_name: t)
      o1 = Otu.create!(taxon_name: t)
      o2 = Otu.create!(taxon_name: t1)

      expect(o2.parent_otu_id).to eq(o0.id)
    end

    specify '.parent_otu_ids' do
      t0 = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
      t = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)
      t1 = Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: t)

      o0 = Otu.create!(taxon_name: t)
      o1 = Otu.create!(taxon_name: t)
      o2 = Otu.create!(taxon_name: t1)

      expect(Otu.parent_otu_ids(Otu.where(id: o2.id)).first.valid_ancestor_otu_ids).to eq( "#{o0.id},#{o1.id}")
    end

    specify '#parent_otu_id 3 (no OTU in parent chain)' do
      t0 = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
      t = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)
      t1 = Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: t)

      o2 = Otu.create!(taxon_name:t1)
      expect(o2.parent_otu_id).to eq(nil)
    end
  end

  context 'associations' do
    context 'has many' do
      specify 'taxon determinations' do
        expect(otu.taxon_determinations << TaxonDetermination.new).to be_truthy
      end

      specify 'contents' do
        expect(otu.contents << ::Content.new).to be_truthy
      end

      specify 'topics' do
        expect(otu.content_topics << Topic.new).to be_truthy
      end
    end
  end

  specify 'without #name or #taxon_name_id is invalid' do
    expect(otu.valid?).to be_falsey
  end

  specify 'valid assigned a taxon_name, not taxon_name_id, nor id' do
    otu.taxon_name = Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))
    expect(otu.valid?).to be_truthy
  end

  specify 'invalid assigned a non-persisted taxon_name' do
    otu.taxon_name = Protonym.new
    expect(otu.valid?).to be_falsey
  end

  specify '#name' do
    expect(otu).to respond_to(:name)
  end

  # TODO: Deprecate for helper method
  specify '#otu_name should be the taxon name cached_html' do
    expect(otu.otu_name).to eq(nil)

    t = FactoryBot.create(:relationship_species)
    t.reload
    expect(t.valid?).to be_truthy

    otu.taxon_name = t
    expect(otu.otu_name).to eq('<i>Erythroneura vitis</i> McAtee, 1900')

    otu.name = 'Foo'
    expect(otu.otu_name).to eq('Foo')
  end

  context 'coordination and scope' do
    let!(:root) { FactoryBot.create(:root_taxon_name) }
    let!(:g) { Protonym.create!(name: 'Aus', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }
    let!(:s1) { Protonym.create!(name: 'bus', parent: g, rank_class: Ranks.lookup(:iczn, :species)) } # valid
    let!(:s2) { Protonym.create!(name: 'cus', parent: g, rank_class: Ranks.lookup(:iczn, :species)) } # invalid

    let!(:r) { TaxonNameRelationship::Iczn::Invalidating.create!(subject_taxon_name: s2, object_taxon_name: s1) }

    let!(:o1) { Otu.create!(taxon_name: s1) }
    let!(:o2) { Otu.create!(taxon_name: s2) }
    let!(:o3) { Otu.create!(name: 'none') }

    specify '.descendant_of_taxon_name 1' do
      expect(Otu.descendant_of_taxon_name(root.id)).to contain_exactly(o1, o2)
    end

    specify '.descendant_of_taxon_name 2' do
      expect(Otu.descendant_of_taxon_name(s1.id)).to contain_exactly(o1, o2)
    end

    specify '.descendant_of_taxon_name 3' do
      expect(Otu.descendant_of_taxon_name(s2.id)).to contain_exactly()
    end

    specify '.coordinate_otus 1' do
      expect(Otu.coordinate_otus(o1.id).map(&:id)).to contain_exactly(o1.id, o2.id)
    end

    specify '.coordinate_otus 2' do
      expect(Otu.coordinate_otus(o2.id).map(&:id)).to contain_exactly(o1.id, o2.id)
    end

    specify '.coordinate_otus 3' do
      expect(Otu.coordinate_otus(o3.id).map(&:id)).to contain_exactly(o3.id)
    end

    specify '#coordinate_with? 1' do
      expect(o1.coordinate_with?(o1.id)).to be_truthy
    end

    specify '#coordinate_with? 2' do
      expect(o1.coordinate_with?(o2.id)).to be_truthy
    end

    specify '#coordinate_with? 3' do
      expect(o2.coordinate_with?(o1.id)).to be_truthy
    end

    specify '#coordinate_with? 4' do
      expect(o3.coordinate_with?(o1.id)).to be_falsey
    end
  end

  context 'complex interactions' do
    context 'distribution' do
      let(:a_d1) { FactoryBot.create(:valid_asserted_distribution) }
      let(:a_d2) { FactoryBot.create(:valid_asserted_distribution) }
      let(:a_d3) { FactoryBot.create(:valid_asserted_distribution) }
      let(:otu1) { a_d1.asserted_distribution_object }
      let(:otu2) { a_d2.asserted_distribution_object }
      let(:c_e1) { FactoryBot.create(:valid_collecting_event) }
      let(:c_e2) { FactoryBot.create(:valid_collecting_event) }
      let(:c_e3) { FactoryBot.create(:valid_collecting_event) }
      let(:c_o1) { FactoryBot.create(:valid_collection_object, {collecting_event: c_e1}) }
      let(:c_o2) { FactoryBot.create(:valid_collection_object, {collecting_event: c_e2}) }
      let(:c_o3) { FactoryBot.create(:valid_collection_object, {collecting_event: c_e3}) }

      let(:t_d1) { FactoryBot.create(:valid_taxon_determination, {otu: otu1, taxon_determination_object: c_o1}) }

      let(:t_d2) { FactoryBot.create(:valid_taxon_determination, {otu: otu2, taxon_determination_object: c_o2}) }
      let(:t_d3) { FactoryBot.create(:valid_taxon_determination, {otu: otu1, taxon_determination_object: c_o3}) }

      before(:each) {
        a_d3.asserted_distribution_object = otu1
        [a_d1, a_d2, a_d3,
         otu1, otu2,
         c_e1, c_e2, c_e3,
         c_o1, c_o2, c_o3,
         t_d1, t_d2, t_d3].map(&:save)
      }

      specify 'the otu can find its asserted distribution' do
        a_ds1 = otu1.asserted_distributions
        a_ds2 = otu2.asserted_distributions
        expect(a_ds1.count).to eq(2)
        expect(a_ds1).to contain_exactly(a_d1, a_d3)
        expect(a_ds2.count).to eq(1)
        expect(a_ds2).to contain_exactly(a_d2)
      end

      specify 'the otu can find its taxon_determinations' do
        t_ds1 = otu1.taxon_determinations
        expect(t_ds1.count).to eq(2)
        expect(t_ds1).to contain_exactly(t_d1, t_d3)

        t_ds2 = otu2.taxon_determinations
        expect(t_ds2.count).to eq(1)
        expect(t_ds2).to contain_exactly(t_d2)
      end

      specify 'the otu can find its collecting_events' do
        c_es1 = otu1.collecting_events
        expect(c_es1.count).to eq(2)
        expect(c_es1).to contain_exactly(c_e1, c_e3)

        c_es2 = otu2.collecting_events
        expect(c_es2.count).to eq(1)
        expect(c_es2).to contain_exactly(c_e2)
      end
    end
  end

  context 'scopes' do
    let!(:t) { FactoryBot.create(:relationship_species) }
    let!(:o) { Otu.create(taxon_name: t) }

    specify '.for_taxon_name(taxon_name) handles integers' do
      expect(Otu.for_taxon_name(t.to_param)).to contain_exactly(o)
    end

    specify '.for_taxon_name(taxon_name) handles taxon name instance' do
      expect(Otu.for_taxon_name(t)).to contain_exactly(o)
    end

    specify '.for_taxon_name(taxon_name) handles nestedness' do
      expect(Otu.for_taxon_name(t.parent)).to contain_exactly(o)
    end
  end

  context 'used recently' do
    before do
      otu.name = 'Foo recently'
      otu.save!
      PinboardItem.create!(pinned_object: o2, is_inserted: true, user_id: 1)
    end

    let(:o2) { Otu.create(name: 'o2') }
    let(:s) { FactoryBot.create(:valid_specimen) }
    let!(:content) { FactoryBot.create(:valid_content, otu:) }
    let!(:biological_association) { FactoryBot.create(:valid_biological_association, biological_association_subject: o2, biological_association_object: otu) }

    let!(:asserted_distribution) { FactoryBot.create(:valid_asserted_distribution, asserted_distribution_object: otu) }

    specify ".used_recently('Content')" do
      expect(Otu.used_recently(otu.created_by_id, otu.project_id,'Content').to_a).to include(otu.id)
    end

    specify ".used_recently('BiologicalAssociation')" do
      expect(Otu.used_recently(otu.created_by_id, otu.project_id,'BiologicalAssociation').to_a).to include(otu.id)
    end

    specify '.selected_optimized 1' do
      expect(Otu.select_optimized(otu.created_by_id, otu.project_id, 'BiologicalAssociation')[:recent].map(&:id) ).to contain_exactly(otu.id, o2.id)
    end

    specify '.selected_optimized 2' do
      expect(Otu.select_optimized(otu.created_by_id, otu.project_id, 'Content')[:quick].map(&:id)).to contain_exactly(otu.id, o2.id)
    end

    specify '.selected_optimized 3' do
      expect(Otu.select_optimized(otu.created_by_id, otu.project_id, 'AssertedDistribution')[:quick].map(&:id)).to contain_exactly(otu.id, o2.id)
    end
  end

  context '.batch_update' do
    let(:t0) {Protonym.create!(name: 'Ayo', rank_class: Ranks.lookup(:iczn, :order), parent: FactoryBot.create(:root_taxon_name))}
    let(:t) {Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: t0)}

    specify 'sync' do

      o0 = Otu.create!(taxon_name:t0, name: 'o1')
      o1 = Otu.create!(taxon_name:t0, name: 'o2')

      q = ::Queries::Otu::Filter.new({otu_id: [o0.id, o1.id]})

      params = {
        async_cutoff: 3,
        otu: { taxon_name_id: t.id },
      }.merge(otu_query: q.params)

      response = Otu.batch_update(params).to_json

      expect(response[:updated]).to include(o0.id, o1.id)
      expect(response[:not_updated]).to eq([])
      expect(o0.reload.taxon_name).to eq t
      expect(o1.reload.taxon_name).to eq t
    end

    specify 'async' do
      o0 = Otu.create!(taxon_name:t0, name: 'o1')
      o1 = Otu.create!(taxon_name:t0, name: 'o2')

      q = ::Queries::Otu::Filter.new({otu_id: [o0.id, o1.id]})

      params = {
        async_cutoff: 1,
        otu: { taxon_name_id: t.id },
        user_id: Current.user_id,
        project_id: Current.project_id
      }.merge(otu_query: q.params)

      response = Otu.batch_update(params).to_json

      sleep(2) # jobs trigger in 2 seconds
      Delayed::Worker.new.work_off

      expect(response[:total_attempted]).to eq(2)
      expect(response[:async]).to eq(true)

      expect(o0.reload.taxon_name).to eq t
      expect(o1.reload.taxon_name).to eq t
    end

  end

  context '.split_morphospecies_name' do
    specify 'two words' do
      expect(Otu.split_morphospecies_name('Aus bus')).to eq(['Aus', 'bus'])
    end

    specify 'extra whitespace' do
      expect(Otu.split_morphospecies_name('  Aus   bus  ')).to eq(['Aus', 'bus'])
    end

    specify 'one word' do
      expect(Otu.split_morphospecies_name('Aus')).to be_nil
    end

    specify 'three words' do
      expect(Otu.split_morphospecies_name('Aus bus cus')).to be_nil
    end
  end

  context '.create_morphospecies_otu' do
    let!(:root) { FactoryBot.create(:root_taxon_name) }
    let!(:genus) { Protonym.create!(name: 'Aus', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }

    specify 'creates a new Otu under the resolved genus' do
      o = Otu.create_morphospecies_otu(name: 'Aus bus', project_id: Current.project_id, user_id: Current.user_id)
      expect(o).to be_persisted
      expect(o.taxon_name_id).to eq(genus.id)
      expect(o.name).to eq('bus')
    end

    specify 'returns an already-existing Otu instead of duplicating it' do
      existing = Otu.create!(project_id: Current.project_id, taxon_name_id: genus.id, name: 'bus')

      expect {
        result = Otu.create_morphospecies_otu(name: 'Aus bus', project_id: Current.project_id, user_id: Current.user_id)
        expect(result).to eq(existing)
      }.not_to change(Otu, :count)
    end

    specify 'raises when no genus matches' do
      expect {
        Otu.create_morphospecies_otu(name: 'Bus cus', project_id: Current.project_id, user_id: Current.user_id)
      }.to raise_error(ArgumentError, /No genus named/)
    end

    specify 'raises when the genus is ambiguous' do
      other_family = Protonym.create!(name: 'Busidae', parent: root, rank_class: Ranks.lookup(:iczn, :family))
      Protonym.create!(name: 'Aus', parent: other_family, rank_class: Ranks.lookup(:iczn, :genus))

      expect {
        Otu.create_morphospecies_otu(name: 'Aus bus', project_id: Current.project_id, user_id: Current.user_id)
      }.to raise_error(ArgumentError, /ambiguous/)
    end

    specify 'raises when name is not two words' do
      expect {
        Otu.create_morphospecies_otu(name: 'Aus', project_id: Current.project_id, user_id: Current.user_id)
      }.to raise_error(ArgumentError, /two-word/)
    end

    specify 'a same-named Subgenus (e.g. the nominotypical subgenus) is not treated as a genus match' do
      Protonym.create!(name: 'Aus', parent: genus, rank_class: Ranks.lookup(:iczn, :subgenus))

      o = Otu.create_morphospecies_otu(name: 'Aus bus', project_id: Current.project_id, user_id: Current.user_id)
      expect(o.taxon_name_id).to eq(genus.id)
    end
  end

  context '#unused?' do
    let(:otu) { FactoryBot.create(:valid_otu) }

    specify 'true when OTU has no related data' do
      expect(otu.unused?).to be true
    end

    specify 'false when OTU has citations' do
      otu.citations.create!(source: FactoryBot.create(:valid_source))
      expect(otu.unused?).to be false
    end

    specify 'false when OTU has non-UUID identifiers' do
      otu.identifiers.create!(type: 'Identifier::Local::OtuUtility', namespace: FactoryBot.create(:valid_namespace), identifier: '123')
      expect(otu.unused?).to be false
    end
  end

  context '::associated_with_key' do
    let(:root_lead) { FactoryBot.create(:valid_lead) }
    let(:child_lead) { root_lead.children.create!(text: 'child') }

    specify 'finds otus from both lead.otu_id and lead_items' do
      otu_on_lead = FactoryBot.create(:valid_otu)
      otu_on_lead_item = FactoryBot.create(:valid_otu)

      root_lead.update!(otu: otu_on_lead)
      child_lead.update!(otu: otu_on_lead_item)
      FactoryBot.create(:valid_lead_item, lead: child_lead, otu: otu_on_lead_item)

      expect(Otu.associated_with_key(root_lead))
        .to contain_exactly(otu_on_lead, otu_on_lead_item)
    end

    specify 'does not include otus from unrelated leads' do
      other_lead = FactoryBot.create(:valid_lead)
      otu = FactoryBot.create(:valid_otu)
      other_lead.update!(otu: otu)

      expect(Otu.associated_with_key(root_lead)).to be_empty
    end
  end

  context 'concerns' do
    it_behaves_like 'citations'
    it_behaves_like 'data_attributes'
    it_behaves_like 'identifiable'
    it_behaves_like 'notable'
    it_behaves_like 'taggable'
    it_behaves_like 'is_data'
  end

  context '#absent_and_ancestor_absent_field_occurrences' do
    let(:root)        { FactoryBot.create(:root_taxon_name) }
    let(:order_name)  { Protonym.create!(name: 'Orderia',  rank_class: Ranks.lookup(:iczn, :order),  parent: root) }
    let(:family_name) { Protonym.create!(name: 'Orderidae', rank_class: Ranks.lookup(:iczn, :family), parent: order_name) }
    let(:genus_name)  { Protonym.create!(name: 'Orderus',  rank_class: Ranks.lookup(:iczn, :genus),  parent: family_name) }

    let(:order_otu)  { Otu.create!(taxon_name: order_name) }
    let(:family_otu) { Otu.create!(taxon_name: family_name) }
    let(:genus_otu)  { Otu.create!(taxon_name: genus_name) }

    def absent_fo_for(target_otu)
      fo = FactoryBot.create(:valid_field_occurrence, is_absent: true, total: 0)
      fo.taxon_determinations.first.update!(otu: target_otu)
      fo
    end

    specify 'includes absent field occurrence determined by the exact OTU' do
      fo = absent_fo_for(genus_otu)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).to include(fo)
    end

    specify 'includes absent field occurrence determined by an immediate ancestor OTU' do
      fo = absent_fo_for(family_otu)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).to include(fo)
    end

    specify 'includes absent field occurrence determined by a higher ancestor OTU' do
      fo = absent_fo_for(order_otu)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).to include(fo)
    end

    specify 'excludes present (is_absent: false) field occurrence for the exact OTU' do
      fo = FactoryBot.create(:valid_field_occurrence)
      fo.taxon_determinations.first.update!(otu: genus_otu)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).not_to include(fo)
    end

    specify 'excludes absent field occurrence determined by an unrelated OTU' do
      unrelated_otu = Otu.create!(name: 'unrelated')
      fo = absent_fo_for(unrelated_otu)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).not_to include(fo)
    end

    specify 'excludes absent field occurrence where the current determination is a descendant, not ancestor' do
      species_name = Protonym.create!(name: 'orderia', rank_class: Ranks.lookup(:iczn, :species), parent: genus_name)
      species_otu  = Otu.create!(taxon_name: species_name)
      fo = absent_fo_for(species_otu)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).not_to include(fo)
    end

    specify 'excludes absent field occurrence with a non-current (position > 1) determination pointing to ancestor OTU' do
      fo = FactoryBot.create(:valid_field_occurrence, is_absent: true, total: 0)
      original_det = fo.taxon_determinations.first
      original_det.update!(otu: family_otu)
      # Add a new determination (becomes position 1, pushing original to position 2)
      fo.taxon_determinations.create!(otu: Otu.create!(name: 'other'), taxon_determination_object: fo)
      expect(genus_otu.absent_and_ancestor_absent_field_occurrences).not_to include(fo)
    end

    specify 'returns empty when target OTU has no taxon_name_id and no direct absent FO' do
      nameless_otu = Otu.create!(name: 'nameless')
      expect(nameless_otu.absent_and_ancestor_absent_field_occurrences).to be_empty
    end

    specify 'returns direct absent FO when target OTU has no taxon_name_id' do
      nameless_otu = Otu.create!(name: 'nameless')
      fo = absent_fo_for(nameless_otu)
      expect(nameless_otu.absent_and_ancestor_absent_field_occurrences).to include(fo)
    end
  end

  context 'when its taxon name changes' do
    include ActiveJob::TestHelper

    let(:family) { FactoryBot.create(:relationship_family, name: 'Aidae') }
    let(:genus) {
      Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family)
    }
    let(:other_genus) {
      Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: family)
    }
    let!(:named_otu) { Otu.create!(taxon_name: genus) }
    let!(:asserted_distribution) {
      FactoryBot.create(:valid_asserted_distribution, asserted_distribution_object: named_otu)
    }

    specify 'rebuilds DwcOccurrences of its asserted distributions' do
      perform_enqueued_jobs { named_otu.update!(taxon_name: other_genus) }
      expect(asserted_distribution.dwc_occurrence.reload.genus).to eq('Bus')
    end

    specify 'rebuilds DwcOccurrences of its asserted distributions when it becomes a synonym' do
      perform_enqueued_jobs {
        TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(
          subject_taxon_name: genus, object_taxon_name: other_genus
        )
      }
      expect(asserted_distribution.dwc_occurrence.reload.genus).to eq('Bus')
    end
  end

end
