require 'rails_helper'

describe DwcOccurrence, type: :model, group: [:darwin_core] do
  include ActiveJob::TestHelper

  # This now creates a dwc_occurrence by default
  let(:collection_object) { FactoryBot.create(:valid_specimen, no_dwc_occurrence: false) }
  let(:collecting_event) { FactoryBot.create(:valid_collecting_event) }

  let(:dwc_occurrence) { DwcOccurrence.new }

  let(:source_human) { FactoryBot.create(:valid_source_human) }
  let(:source_bibtex) { FactoryBot.create(:valid_source_bibtex) }
  let(:asserted_distribution) { FactoryBot.create(:valid_asserted_distribution) }

  context '#classification' do
    let(:dwc_occurrence) {
      DwcOccurrence.new(
        genus: 'Aus', family: 'Aidae', dwcClass: 'Insecta', order: '',
        scientificName: 'Aus bus', locality: 'Here'
      )
    }

    specify 'returns present taxon values, highest rank first' do
      expect(dwc_occurrence.classification.to_a).to eq([
        ['class', 'Insecta'],
        ['family', 'Aidae'],
        ['genus', 'Aus'],
        ['scientificName', 'Aus bus']
      ])
    end
  end

  specify '.target_occurrence_columns must include occurrenceID' do
    expect(DwcOccurrence.target_occurrence_columns).to include(:occurrenceID)
  end

  specify 'extending predicates' do
    include ActiveJob::TestHelper

    s1 = Specimen.create!(collecting_event:)
    s2 = Specimen.create!(collecting_event:)
    s3 = Specimen.create!

    ce1 = collecting_event

    p1 = FactoryBot.create(:valid_predicate)
    p2 = FactoryBot.create(:valid_predicate)
    p3 = FactoryBot.create(:valid_predicate)
    d1 = InternalAttribute.create!(attribute_subject: s1, predicate: p1, value: 1)
    d2 = InternalAttribute.create!(attribute_subject: s2, predicate: p1, value: 2)
    d3 = InternalAttribute.create!(attribute_subject: ce1, predicate: p3, value: 'my_ce_attribute')

    p1_header = 'TW:DataAttribute:CollectionObject:' + p1.name
    p2_header = 'TW:DataAttribute:CollectionObject:' + p2.name
    p3_header = 'TW:DataAttribute:CollectingEvent:' + p3.name

    scope = DwcOccurrence.where(project_id:)

    predicate_extensions = {
      collection_object_predicate_id: [p1.id, p2.id],
      collecting_event_predicate_id: [p3.id] }

    download = Export::Dwca.download_async(
      scope,
      'https://example.org/dwca_url',
      predicate_extensions:,
      project_id: Current.project_id,
      user_id: Current.user_id
    )

    ::DwcaCreateDownloadJob.perform_now(download.id, core_scope: scope, predicate_extensions:, project_id: Current.project_id, user_id: Current.user_id)

    tbl = Spec::Support::Utilities::Dwca.extract_data_tsv_table(download.file_path)

    expect(tbl.headers).to include(p1_header)
    expect(tbl.headers).not_to include(p2_header)   # header shouldn't be included if no predicate values are present
    expect(tbl.headers).to include(p3_header)

    expect(tbl.first[p1_header]).to eq '1'
    expect(tbl.first[p2_header]).to be_nil
    expect(tbl.first[p3_header]).to eq 'my_ce_attribute'

    expect(tbl[1][p1_header]).to eq '2'
    expect(tbl[1][p2_header]).to be_nil
    expect(tbl[1][p3_header]).to eq 'my_ce_attribute'

    expect(tbl[2][p1_header]).to be_nil
    expect(tbl[2][p2_header]).to be_nil
    expect(tbl[2][p3_header]).to be_nil
  end

  specify '.set_dwc_occurrence update is set' do
    s = Specimen.create!
    t = s.dwc_occurrence.updated_at
    s.dwc_occurrence.update!(rebuild_set: '123')
    s.set_dwc_occurrence
    expect(s.dwc_occurrence.updated_at > t).to be_truthy
  end

  specify '.set_dwc_occurrence stale is cleared' do
    s = Specimen.create!
    expect(s.dwc_occurrence.rebuild_set).to eq(nil)
    s.dwc_occurrence.update!(rebuild_set: '123')
    s.set_dwc_occurrence
    expect(s.dwc_occurrence.rebuild_set).to eq(nil)
  end

  specify '#dwc_occurrence_id is created on .set_dwc_occurrence' do
    s = Specimen.create!(no_dwc_occurrence: true)
    expect(s.dwc_occurrence_id).to eq(nil)
    s.set_dwc_occurrence
    expect(collection_object.dwc_occurrence_id).to eq(collection_object.identifiers.first.identifier)
  end

  specify '.by_collection_object_filter 1' do
    3.times { Specimen.create }

    # Failing without utc, what has changed?
    f = ::Queries::CollectionObject::Filter.new(user_date_start: Time.now.utc.to_date.to_s).all

    a = DwcOccurrence.by_collection_object_filter(
      filter_scope: f,
      project_id: Current.project_id
    )

    expect(a.first.basisOfRecord).to eq('PreservedSpecimen')
  end

  specify '.by_collection_object_filter 2' do
    Specimen.create!(created_at: 2.days.ago, updated_at: 2.days.ago)
    3.times { Specimen.create }
    f = ::Queries::CollectionObject::Filter.new(user_date_start: Time.now.utc.to_date.to_s).all
    a = DwcOccurrence.by_collection_object_filter(
      filter_scope: f,
      project_id: Current.project_id
    )

    expect(a.size).to eq(3)
  end

  # Presently unused pattern
  specify 'collection_object filter merge' do
    a = ::Queries::CollectionObject::Filter.new(on_loan: true).all

    FactoryBot.create(:valid_loan_item, loan_item_object: collection_object)

    # A canary, shouldn't be present since not on loan
    c = FactoryBot.create(:valid_specimen, no_dwc_occurrence: false)

    # A merge with two different from: targets fails no
    #   if we come back to this see `.and()`
    b = DwcOccurrence.object_join('CollectionObject').merge(a)

    expect(b.all.count).to eq(1)
  end

  specify '#dwc_occurrence_id' do
    dwc_occurrence.dwc_occurrence_object = collection_object
    expect(collection_object.dwc_occurrence_id).to eq(collection_object.identifiers.first.identifier)
  end

  specify 'occurrences get proxy uuids 1' do
    dwc_occurrence.dwc_occurrence_object = collection_object # saves the record
    expect(collection_object.identifiers.count).to eq(1)
  end

  specify 'occurrences get proxy uuids, but not new ones' do
    # This saves collection_object, which triggers both DwC indexing and creation of an identifier
    # a = Identifier::Global::Uuid.create!(identifier_object: collection_object, is_generated: true)

    collection_object.identifiers_attributes = [{type: 'Identifier::Global::Uuid', is_generated: true}]
    collection_object.save!
    a = collection_object.identifiers.first
    expect(Identifier.count).to eq(1)
    dwc_occurrence.dwc_occurrence_object = collection_object # saves the record
    expect(collection_object.identifiers.first.identifier).to eq(a.identifier)
  end

  context 'validation' do
    # specify '#basisOfRecord is required' do
    #   expect(dwc_occurrence.errors.include?(:basisOfRecord)).to be_truthy
    # end

    specify '#dwc_occurrence_object is required' do
      dwc_occurrence.valid?
      expect(dwc_occurrence.errors.include?(:dwc_occurrence_object)).to be_truthy
    end

    context 'the referenced TW' do
      let(:new_dwc_occurrence) { DwcOccurrence.new }

      context '#collection_object' do
        before do
          new_dwc_occurrence.dwc_occurrence_object = collection_object
          new_dwc_occurrence.valid?
        end

        specify 'occurs only once' do
          expect(new_dwc_occurrence.errors.include?(:dwc_occurrence_object_id)).to be_truthy
        end
      end
    end
  end

  context '#basisOfRecord, on validation ' do
    context 'when collection object is provided' do
      before do
        dwc_occurrence.dwc_occurrence_object = collection_object
        dwc_occurrence.valid? # triggers before_validate callbacks
      end

      specify 'is automatically set' do
        expect(dwc_occurrence.basisOfRecord).to eq('PreservedSpecimen')
      end
    end

    context 'when collection object has fossil biocuration class' do
      specify 'DwcOccurrence#basis detects fossil' do
        specimen = FactoryBot.create(:valid_specimen, no_dwc_occurrence: false)
        fossil_biocuration_class = FactoryBot.create(:valid_biocuration_class, uri: DWC_FOSSIL_URI)
        specimen.biocuration_classes << fossil_biocuration_class

        expect(specimen.dwc_occurrence.basis).to eq('FossilSpecimen')
      end

      specify 'basisOfRecord changes to FossilSpecimen when fossil biocuration class is added' do
        specimen = FactoryBot.create(:valid_specimen, no_dwc_occurrence: false)
        expect(specimen.dwc_occurrence.basisOfRecord).to eq('PreservedSpecimen')

        fossil_biocuration_class = FactoryBot.create(:valid_biocuration_class, uri: DWC_FOSSIL_URI)
        specimen.biocuration_classes << fossil_biocuration_class

        perform_enqueued_jobs

        expect(specimen.dwc_occurrence.reload.basisOfRecord).to eq('FossilSpecimen')
      end

      specify 'basisOfRecord changes back to PreservedSpecimen when fossil biocuration class is removed' do
        specimen = FactoryBot.create(:valid_specimen, no_dwc_occurrence: false)
        fossil_biocuration_class = FactoryBot.create(:valid_biocuration_class, uri: DWC_FOSSIL_URI)
        specimen.biocuration_classes << fossil_biocuration_class

        perform_enqueued_jobs

        expect(specimen.dwc_occurrence.reload.basisOfRecord).to eq('FossilSpecimen')

        # Destroy the BiocurationClassification to trigger callbacks
        specimen.biocuration_classifications.where(biocuration_class: fossil_biocuration_class).destroy_all

        perform_enqueued_jobs

        expect(specimen.dwc_occurrence.reload.basisOfRecord).to eq('PreservedSpecimen')
      end
    end

    context 'when asserted distribution is provided' do
      before { dwc_occurrence.dwc_occurrence_object = asserted_distribution }

      context 'and source is person' do
        before do
          dwc_occurrence.dwc_occurrence_object.source = source_human
          dwc_occurrence.valid?
        end

        specify 'is set to "HumanObservation"' do
          expect(dwc_occurrence.basisOfRecord).to eq('HumanObservation')
        end
      end

      context 'and source is bibtex' do
        before do
          dwc_occurrence.dwc_occurrence_object.source = source_bibtex
          dwc_occurrence.valid?
        end

        specify 'is set to "MaterialCitation"' do
          expect(dwc_occurrence.basisOfRecord).to eq('MaterialCitation')
        end
      end
    end
  end

  specify '#is_stale? 1' do
    a = collection_object.get_dwc_occurrence
    expect(a.is_stale?).to be_falsey
  end

  specify '#is_stale? 2 (update to collecting event)' do
    a = collection_object.get_dwc_occurrence
    a.update!(updated_at: 2.weeks.ago)
    collecting_event.update!(updated_at: 1.week.ago)
    expect(a.is_stale?).to be_truthy
  end

  specify '#is_stale? 3 (new taxon determination)' do
    a = collection_object.get_dwc_occurrence
    a.update!(updated_at: 2.weeks.ago)

    b = TaxonDetermination.new(otu: FactoryBot.create(:valid_otu))
    collection_object.taxon_determinations << b

    expect(a.is_stale?).to be_truthy
  end

  specify '#is_stale? 4 (reordered taxon determination, no timestamp)' do
    a = collection_object.get_dwc_occurrence
    a.update!(updated_at: 2.weeks.ago)

    b = TaxonDetermination.new(otu: FactoryBot.create(:valid_otu))
    collection_object.taxon_determinations << b

    c = TaxonDetermination.new(otu: FactoryBot.create(:valid_otu))
    collection_object.taxon_determinations << c

    expect(a.is_stale?).to be_truthy

    b.move_to_top

    expect(a.is_stale?).to be_truthy
  end

  context 'otu_id' do
    specify 'is set from CollectionObject current determination' do
      otu = FactoryBot.create(:valid_otu)
      FactoryBot.create(:valid_taxon_determination, otu: otu, taxon_determination_object: collection_object)
      d = collection_object.set_dwc_occurrence
      expect(d.otu_id).to eq(otu.id)
    end

    specify 'is set from AssertedDistribution' do
      d = asserted_distribution.set_dwc_occurrence
      expect(d.otu_id).to eq(asserted_distribution.otu.id)
    end

    specify 'updates when current TaxonDetermination changes via reordering' do
      otu1 = FactoryBot.create(:valid_otu)
      otu2 = FactoryBot.create(:valid_otu)
      td1 = FactoryBot.create(:valid_taxon_determination, otu: otu1, taxon_determination_object: collection_object)
      td2 = FactoryBot.create(:valid_taxon_determination, otu: otu2, taxon_determination_object: collection_object)

      d = collection_object.set_dwc_occurrence
      expect(d.otu_id).to eq(otu2.id) # td2 added last, so it's at position 1 (current)

      td1.move_to_top # triggers DwcOccurrenceHooks rebuild job
      perform_enqueued_jobs
      expect(d.reload.otu_id).to eq(otu1.id)
    end

    specify 'is not exported in occurrence exports' do
      expect(DwcOccurrence.target_occurrence_columns).not_to include(:otu_id)
    end

    specify 'is not exported in checklist exports' do
      expect(Export::Dwca::Checklist::Data::CHECKLIST_TAXON_EXTENSION_COLUMNS.keys).not_to include(:otu_id)
    end
  end

end
