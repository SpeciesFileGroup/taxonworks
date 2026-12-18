require 'rails_helper'

describe Queries::DwcOccurrence::Filter, type: :model, group: [:dwc_occurrence] do
  include ActiveJob::TestHelper

  let(:query) { Queries::DwcOccurrence::Filter.new({}) }

  specify '#initialize' do
    expect(Queries::DwcOccurrence::Filter.new({})).to be_truthy
  end

  specify '#collection_object_query' do
    a = Specimen.create!
    Specimen.create!

    b = ::Queries::CollectionObject::Filter.new(collection_object_id: a.id)

    query.collection_object_query = b

    perform_enqueued_jobs
    expect(query.all).to contain_exactly(a.dwc_occurrence)
  end

  specify '#person_id georeferencer' do
    p = FactoryBot.create(:valid_person)
    g = FactoryBot.create(:valid_georeference)
    Georeferencer.create!(person: p, role_object: g)

    s = Specimen.create!(collecting_event: g.collecting_event)
    f = FactoryBot.create(:valid_field_occurrence, collecting_event: g.collecting_event)
    Specimen.create!

    query.person_id = [p.id]

    expect(query.all).to contain_exactly(s.dwc_occurrence, f.dwc_occurrence)
  end

  specify '#person_id collector' do
    p = FactoryBot.create(:valid_person)
    c = FactoryBot.create(:valid_collecting_event)
    Collector.create!(person: p, role_object: c)

    s = Specimen.create!(collecting_event: c)
    f = FactoryBot.create(:valid_field_occurrence, collecting_event: c)
    Specimen.create!

    query.person_id = [p.id]

    expect(query.all).to contain_exactly(s.dwc_occurrence, f.dwc_occurrence)
  end

  specify '#person_id matched through several roles, once' do
    p = FactoryBot.create(:valid_person)
    g = FactoryBot.create(:valid_georeference)
    Georeferencer.create!(person: p, role_object: g)
    Collector.create!(person: p, role_object: g.collecting_event)

    s = Specimen.create!(collecting_event: g.collecting_event)
    Determiner.create!(
      person: p,
      role_object: FactoryBot.create(:valid_taxon_determination, taxon_determination_object: s)
    )
    f = FactoryBot.create(:valid_field_occurrence, collecting_event: g.collecting_event)
    Determiner.create!(person: p, role_object: f.taxon_determinations.first)

    query.person_id = [p.id]

    perform_enqueued_jobs
    expect(query.all).to contain_exactly(s.reload.dwc_occurrence, f.reload.dwc_occurrence)
  end

  specify '#person_id determiner' do
    p = FactoryBot.create(:valid_person)

    s = Specimen.create!
    co_determination = FactoryBot.create(:valid_taxon_determination, taxon_determination_object: s)
    Determiner.create!(person: p, role_object: co_determination)

    f = FactoryBot.create(:valid_field_occurrence)
    Determiner.create!(person: p, role_object: f.taxon_determinations.first)

    FactoryBot.create(:valid_taxon_determination, taxon_determination_object: Specimen.create!)

    query.person_id = [p.id]

    perform_enqueued_jobs
    expect(query.all).to contain_exactly(s.dwc_occurrence, f.dwc_occurrence)
  end

  context '#person_id project scope' do
    let(:p) { FactoryBot.create(:valid_person) }
    let(:other_project) { FactoryBot.create(:valid_project) }

    specify 'by default matches only Current.project_id' do
      collecting_event = FactoryBot.create(:valid_collecting_event)
      Collector.create!(person: p, role_object: collecting_event)
      Specimen.create!(collecting_event:)
      FactoryBot.create(:valid_field_occurrence, collecting_event:)

      perform_enqueued_jobs

      original_project_id = Current.project_id
      begin
        Current.project_id = other_project.id
        q = Queries::DwcOccurrence::Filter.new(person_id: [p.id])
        expect(q.all).to be_empty
      ensure
        Current.project_id = original_project_id
      end
    end

    specify 'with project_id: false matches every role outside Current.project_id' do
      determined = Specimen.create!
      determination = FactoryBot.create(:valid_taxon_determination, taxon_determination_object: determined)
      Determiner.create!(person: p, role_object: determination)

      collecting_event = FactoryBot.create(:valid_collecting_event)
      Collector.create!(person: p, role_object: collecting_event)
      collected = Specimen.create!(collecting_event:)
      observed = FactoryBot.create(:valid_field_occurrence, collecting_event:)

      georeference = FactoryBot.create(:valid_georeference)
      Georeferencer.create!(person: p, role_object: georeference)
      georeferenced = Specimen.create!(collecting_event: georeference.collecting_event)

      perform_enqueued_jobs

      expected = [determined, collected, observed, georeferenced].map { |o| o.reload.dwc_occurrence.id }

      original_project_id = Current.project_id
      begin
        Current.project_id = other_project.id
        q = Queries::DwcOccurrence::Filter.new(person_id: [p.id], project_id: false)
        expect(q.all.pluck(:id)).to contain_exactly(*expected)
      ensure
        Current.project_id = original_project_id
      end
    end
  end

  specify '#year' do
    c = FactoryBot.create(:valid_collecting_event, start_date_year: '1920')
    s = Specimen.create!(collecting_event: c)
    Specimen.create!()

    query.year = '1920'

    perform_enqueued_jobs
    expect(query.all.first.dwc_occurrence_object).to eq(s)
  end

  specify '#empty_rank 1' do
    s = Specimen.create!()
    t = FactoryBot.create(:valid_taxon_determination, taxon_determination_object: s)
   
    n = FactoryBot.create(:iczn_species)
    t.otu.update!(taxon_name: n.parent.parent)
    query.empty_rank = [ t.otu.taxon_name.rank_name ]
  
    perform_enqueued_jobs
    
    expect(query.all).to be_empty
  end

   specify '#empty_rank 2' do
    s = Specimen.create!()
    t = FactoryBot.create(:valid_taxon_determination, taxon_determination_object: s)
    n = FactoryBot.create(:iczn_family)
    t.otu.update!(taxon_name: n.parent.parent)
    query.empty_rank = [ 'genus' ]
   
    perform_enqueued_jobs
    expect(query.all).to contain_exactly(s.dwc_occurrence)
  end

   specify '#empty_rank 3 ' do
    s = Specimen.create!()
    t = FactoryBot.create(:valid_taxon_determination, taxon_determination_object: s)
    n = FactoryBot.create(:iczn_family)
    t.otu.update!(taxon_name: n.parent.parent)
    query.empty_rank = [ 'genus', 'specificEpithet' ]
    
    perform_enqueued_jobs
    expect(query.all).to contain_exactly(s.dwc_occurrence)
  end

  context '#otu_id' do
    let!(:otu) { FactoryBot.create(:valid_otu) }
    let!(:asserted_distribution) {
      FactoryBot.create(:valid_asserted_distribution, asserted_distribution_object: otu)
    }
    let!(:specimen) { Specimen.create! }

    before {
      FactoryBot.create(:valid_taxon_determination, taxon_determination_object: specimen, otu:)
      perform_enqueued_jobs
    }

    specify 'finds rows built from the OTU' do
      expect(Queries::DwcOccurrence::Filter.new(otu_id: otu.id).all)
        .to contain_exactly(asserted_distribution.dwc_occurrence, specimen.dwc_occurrence)
    end
  end

end
