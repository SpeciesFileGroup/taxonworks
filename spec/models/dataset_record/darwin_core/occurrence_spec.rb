require 'rails_helper'

describe 'DatasetRecord::DarwinCore::Occurrence', type: :model do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @root = FactoryBot.create(:root_taxon_name)
    end

  after(:all) { DatabaseCleaner.clean }

  context 'when importing existing collector IDs' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping
      @collector_a = FactoryBot.create(:valid_person, id: 813301, type: 'Person::Vetted')
      @collector_b = FactoryBot.create(:valid_person, id: 813302)
      @collector_org_a = FactoryBot.create(:valid_organization, id: 813301)
      @collector_org_b = FactoryBot.create(:valid_organization, id: 813302)
      Otu.create!(id: 813300, name: 'Collector import OTU')
      FactoryBot.create(:valid_namespace, short_name: 'COLLECTOR-FIELD')
      @collector_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(Rails.root + 'spec/files/import_datasets/occurrences/collector_ids.tsv', 'text/plain'),
        description: 'Existing collectors'
      ).tap(&:stage)
      @collector_rows = @collector_dataset.core_records.order(:id).to_h do |record|
        record.import
        [record.get_field_value(:occurrenceID), record]
      end
    end

    after(:all) { DatabaseCleaner.clean }

    def collector_event(row_name)
      record = @collector_rows.fetch(row_name)
      type, data = record.metadata.fetch('imported_objects').first
      type.classify.constantize.find(data.fetch('id')).collecting_event
    end

    it 'recognizes the new column as mapped' do
      index = @collector_rows['single'].send(:get_field_mapping, 'TW:CollectingEvent:collector_ids')
      expect(@collector_dataset.core_records_mapped_fields).to include(index)
    end

    it 'uses existing vetted and unvetted people in input order, trimming and deduplicating references' do
      expect(collector_event('single').collectors.pluck(:id)).to eq([@collector_a.id])
      expect(collector_event('ordered').collectors.pluck(:id)).to eq([@collector_b.id, @collector_a.id])
      expect(collector_event('ordered').verbatim_collectors).to eq('Unrelated Collector')
      expect(Person.count).to eq(3) # The two existing people and the blank-cell name fallback.
      expect(Organization.count).to eq(2)
    end

    it 'accepts uppercase and mixed-case prefixes while preserving order and deduplicating IDs' do
      expect(@collector_rows['mixed-case'].status).to eq('Imported')
      expect(collector_event('mixed-case').collectors.pluck(:id)).to eq([@collector_b.id, @collector_a.id])
    end

    it 'imports organization collectors and preserves recordedBy as verbatim text' do
      expect(@collector_rows['organization'].status).to eq('Imported')
      event = collector_event('organization')
      expect(event.collectors_organization.pluck(:id)).to eq([@collector_org_a.id])
      expect(event.collectors).to be_empty
      expect(event.verbatim_collectors).to eq('Organization label')
    end

    it 'preserves mixed collector order, distinguishes agent types, and deduplicates case variants' do
      event = collector_event('mixed-agents')
      expect(event.collector_roles.order(:position).pluck(:person_id, :organization_id)).to eq([
        [nil, @collector_org_a.id], [@collector_a.id, nil],
        [nil, @collector_org_b.id], [@collector_b.id, nil]
      ])
      expect(event.collector_roles.order(:position).pluck(:position)).to eq([1, 2, 3, 4])
      expect(event.verbatim_collectors).to eq('Mixed label')
    end

    it 'supports HumanObservation collectors' do
      expect(@collector_rows['observation'].status).to eq('Imported')
      expect(collector_event('observation').collectors.pluck(:id)).to eq([@collector_a.id, @collector_b.id])
      expect(@collector_rows['organization-observation'].status).to eq('Imported')
      expect(collector_event('organization-observation').collectors_organization.pluck(:id)).to eq([@collector_org_a.id])
      expect(@collector_rows['mixed-observation'].status).to eq('Imported')
      expect(collector_event('mixed-observation').collector_roles.order(:position).pluck(:person_id, :organization_id)).to eq(
        collector_event('mixed-agents').collector_roles.order(:position).pluck(:person_id, :organization_id)
      )
    end

    it 'falls back to name parsing for blank IDs and preserves explicit verbatim overrides' do
      expect(collector_event('blank').collectors.first.last_name).to eq('Observer')
      expect(collector_event('verbatim').verbatim_collectors).to eq('Explicit label')
    end

    it 'reuses matching collecting events through either identifier' do
      expect(collector_event('event-match')).to eq(collector_event('event-seed'))
      expect(collector_event('field-match')).to eq(collector_event('field-seed'))
      expect(collector_event('mixed-event-match')).to eq(collector_event('mixed-event-seed'))
      expect(collector_event('mixed-field-match')).to eq(collector_event('mixed-field-seed'))
    end

    it 'rejects different collector lists without changing shared events' do
      %w[event-reordered event-missing event-additional field-mismatch
         mixed-event-reordered mixed-event-people-only event-extra-organization event-wrong-agent-type
         mixed-field-reordered mixed-field-people-only].each do |name|
        record = @collector_rows.fetch(name)
        expect(record.status).to eq('Errored')
        expect(record.metadata.dig('error_data', 'messages')).to have_key('TW:CollectingEvent:collector_ids')
        expect(record.metadata['imported_objects']).to be_nil
      end
      expect(collector_event('event-seed').collectors.pluck(:id)).to eq([@collector_a.id, @collector_b.id])
      expect(collector_event('field-seed').collectors.pluck(:id)).to eq([@collector_a.id])
      %w[mixed-event-seed mixed-field-seed].each do |name|
        expect(collector_event(name).collector_roles.order(:position).pluck(:person_id, :organization_id)).to eq([
          [nil, @collector_org_a.id], [@collector_a.id, nil],
          [nil, @collector_org_b.id], [@collector_b.id, nil]
        ])
      end
    end

    it 'rejects malformed and missing references without partial imports or new agents' do
      invalid = @collector_rows.select { |name, _| name.start_with?('invalid-') }.values
      expect(invalid.size).to eq(16)
      invalid.each do |record|
        expect(record.status).to eq('Errored')
        expect(record.metadata.dig('error_data', 'messages')).to have_key('TW:CollectingEvent:collector_ids')
        expect(record.metadata['imported_objects']).to be_nil
      end
      expect(CollectionObject.count + FieldOccurrence.count).to eq(@collector_rows.values.count { |r| r.status == 'Imported' })
    end
  end

  # Calls the parser directly; the `*_ids` import contexts cover it through whole rows.
  context '#parse_agent_references' do
    let(:person_a) { FactoryBot.create(:valid_person) }
    let(:person_b) { FactoryBot.create(:valid_person) }
    let(:organization) { FactoryBot.create(:valid_organization) }
    let(:person_only) { { 'person' => Person } }
    let(:person_or_organization) { { 'person' => Person, 'organization' => Organization } }

    # `A` and `B` in `template` stand for the ids of `person_a` and `person_b`,
    # `ORG` for the id of `organization`.
    def parse(template, agent_types)
      value = template.gsub(/ORG|A|B/, 'ORG' => organization.id.to_s, 'A' => person_a.id.to_s, 'B' => person_b.id.to_s)
      DatasetRecord::DarwinCore::Occurrence.new.send(:parse_agent_references, value, 'ids', agent_types)
    end

    # Type and id, since a Person reloads as its subclass, e.g. Person::Unvetted.
    def keys(agents)
      agents.map { |agent| [agent.class.base_class, agent.id] }
    end

    def parse_error(template, agent_types)
      parse(template, agent_types)
      nil
    rescue DatasetRecord::DarwinCore::InvalidData => e
      e.error_data.fetch('ids').join
    end

    context 'when only one agent type is allowed' do
      ['B|A', ' B | A ', 'B|A|B', '00B|A|B', 'person/B|PERSON/A|person/B'].each do |template|
        specify "'#{template}' gives each person once, in input order" do
          expect(keys(parse(template, person_only))).to eq(keys([person_b, person_a]))
        end
      end

      ['A|person/B', 'person/A|B', 'A|B|person/B', 'A|organization/ORG'].each do |template|
        specify "'#{template}' is rejected for mixing bare and prefixed ids" do
          expect(parse_error(template, person_only)).to eq('Use either all bare ids or all person/ ids, not both')
        end
      end

      {
        'A|' => '',
        '|A' => '',
        'A||B' => '',
        '0' => '0',
        'A|0' => '0',
        'A|-1' => '-1',
        'A|1.5' => '1.5',
        'A|xyz' => 'xyz',
        'A|person/xyz' => 'person/xyz',
        'person/0' => 'person/0'
      }.each do |template, invalid_reference|
        specify "'#{template}' is rejected for '#{invalid_reference}'" do
          expect(parse_error(template, person_only)).to eq(
            "'#{invalid_reference}' is not a valid agent reference; expected [positive integer] or person/[positive integer]"
          )
        end
      end

      specify 'an organization is rejected as an invalid reference' do
        expect(parse_error('organization/ORG', person_only)).to start_with("'organization/#{organization.id}' is not a valid agent reference")
      end

      specify 'missing people are named, for bare and prefixed ids' do
        missing_id = Person.maximum(:id).to_i + 1000

        expect(parse_error("A|#{missing_id}", person_only)).to eq("Agents not found: person/#{missing_id}")
        expect(parse_error("person/A|person/#{missing_id}", person_only)).to eq("Agents not found: person/#{missing_id}")
      end
    end

    context 'when several agent types are allowed' do
      specify 'prefixed ids of different types keep their input order' do
        agents = parse('person/B|organization/ORG|person/A', person_or_organization)
        expect(keys(agents)).to eq(keys([person_b, organization, person_a]))
      end

      ['A', 'A|B', 'A|person/B', 'person/B|A'].each do |template|
        specify "'#{template}' is rejected, since a bare id has no type" do
          expect(parse_error(template, person_or_organization)).to eq(
            "'#{person_a.id}' is not a valid agent reference; expected person/[positive integer] or organization/[positive integer]"
          )
        end
      end
    end
  end

  context 'when importing georeferencers' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping
      @georeferencer_a = FactoryBot.create(:valid_person, id: 811301, type: 'Person::Vetted')
      @georeferencer_b = FactoryBot.create(:valid_person, id: 811302)
      FactoryBot.create(:valid_organization, id: 811301)
      Otu.create!(id: 811300, name: 'Georeferencer import OTU')
      @georeferencer_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(Rails.root + 'spec/files/import_datasets/occurrences/georeferencer_ids.tsv', 'text/plain'),
        description: 'Georeferencers'
      ).tap(&:stage)
      @georeferencer_rows = @georeferencer_dataset.core_records.order(:id).to_h do |record|
        record.import
        [record.get_field_value(:occurrenceID), record]
      end
    end

    after(:all) { DatabaseCleaner.clean }

    def imported_occurrence(row_name)
      type, data = @georeferencer_rows.fetch(row_name).metadata.fetch('imported_objects').first
      type.classify.constantize.find(data.fetch('id'))
    end

    def imported_georeference(row_name)
      imported_occurrence(row_name).collecting_event.georeferences.first
    end

    def verbatim_georeferenced_by(row_name)
      imported_georeference(row_name).internal_attributes.joins(:predicate)
        .where(controlled_vocabulary_terms: { uri: DWC_GEOREFERENCED_BY_URI }).pluck(:value)
    end

    it 'recognizes the georeferencer_ids column as mapped' do
      index = @georeferencer_rows['ids'].send(:get_field_mapping, 'TW:Georeference:georeferencer_ids')
      expect(@georeferencer_dataset.core_records_mapped_fields).to include(index)
    end

    it 'creates georeferencers from georeferencedBy names, reusing people within the dataset' do
      names = imported_georeference('names').georeference_authors
      expect(names.map(&:last_name)).to eq(%w[Doe Smith])
      expect(names.map(&:id)).not_to include(@georeferencer_a.id, @georeferencer_b.id)
      expect(imported_georeference('names-reuse').georeference_authors).to eq([names.first])
    end

    it 'keeps georeferencedBy as a verbatim data attribute' do
      expect(verbatim_georeferenced_by('names')).to eq(['John Doe | Jane Smith'])
      expect(verbatim_georeferenced_by('ids')).to eq(['Verbatim Label'])
    end

    it 'uses existing people from georeferencer_ids in input order, deduplicated, without parsing georeferencedBy' do
      expect(@georeferencer_rows['ids'].status).to eq('Imported')
      georeference = imported_georeference('ids')
      expect(georeference.georeference_authors.pluck(:id)).to eq([@georeferencer_b.id, @georeferencer_a.id])
      expect(georeference.georeferencer_roles.order(:position).pluck(:position)).to eq([1, 2])
      expect(Person.where(last_name: 'Label')).to be_empty
    end

    it 'accepts bare person ids, since georeferencers can only be people' do
      expect(@georeferencer_rows['bare-ids'].status).to eq('Imported')
      expect(imported_georeference('bare-ids').georeference_authors.pluck(:id)).to eq([@georeferencer_b.id, @georeferencer_a.id])
    end

    it 'rejects georeferencer_ids that mix bare and person/ ids' do
      record = @georeferencer_rows.fetch('mixed-ids')
      expect(record.status).to eq('Errored')
      expect(record.metadata.dig('error_data', 'messages', 'TW:Georeference:georeferencer_ids').join).to match(/either all/)
    end

    it 'rejects missing and organization georeferencers' do
      %w[missing-id bare-missing-id organization].each do |name|
        record = @georeferencer_rows.fetch(name)
        expect(record.status).to eq('Errored')
        expect(record.metadata.dig('error_data', 'messages')).to have_key('TW:Georeference:georeferencer_ids')
        expect(record.metadata['imported_objects']).to be_nil
      end
    end

    it 'imports georeferencedBy that does not parse into people as verbatim only, as for recordedBy' do
      expect(@georeferencer_rows['unparseable'].status).to eq('Imported')
      expect(imported_georeference('unparseable').georeferencer_roles).to be_empty
      expect(verbatim_georeferenced_by('unparseable')).to eq(['Smithsonian Institution'])
      expect(imported_occurrence('unparseable').set_dwc_occurrence.georeferencedBy).to eq('Smithsonian Institution')
    end

    it 'gives a person named twice in georeferencedBy one georeferencer role' do
      expect(@georeferencer_rows['repeated-name'].status).to eq('Imported')
      expect(imported_georeference('repeated-name').georeference_authors.map(&:last_name)).to eq(['Person'])
    end

    it 'ignores georeferencers when there are no coordinates to georeference' do
      expect(@georeferencer_rows['no-coordinates'].status).to eq('Imported')
      expect(imported_occurrence('no-coordinates').collecting_event.georeferences).to be_empty
      expect(Person.where(last_name: 'Here')).to be_empty
    end

    it 'accepts georeferencer_ids matching the preferred georeference of a reused collecting event' do
      expect(@georeferencer_rows['event-match'].status).to eq('Imported')
      event = imported_occurrence('event-match').collecting_event
      expect(event).to eq(imported_occurrence('event-seed').collecting_event)
      expect(event.georeferences.count).to eq(1)
    end

    it 'rejects georeferencer_ids that differ from the preferred georeference of a reused collecting event' do
      record = @georeferencer_rows.fetch('event-mismatch')
      expect(record.status).to eq('Errored')
      expect(record.metadata.dig('error_data', 'messages')).to have_key('TW:Georeference:georeferencer_ids')
      expect(record.metadata['imported_objects']).to be_nil
      expect(imported_georeference('event-seed').georeference_authors.pluck(:id)).to eq([@georeferencer_a.id, @georeferencer_b.id])
    end

    it 'does not check georeferencedBy names or a reused collecting event without a georeference' do
      expect(@georeferencer_rows['event-names'].status).to eq('Imported')
      expect(Person.where(last_name: 'Else')).to be_empty
      expect(@georeferencer_rows['bare-event-match'].status).to eq('Imported')
      expect(imported_occurrence('bare-event-match').collecting_event.georeferences).to be_empty
    end

    it 'does not run per-record DwC refresh hooks for the georeference and its annotations' do
      [Georeference, Georeferencer, InternalAttribute, Note].each do |klass|
        expect_any_instance_of(klass).not_to receive(:update_dwc_occurrence)
      end
      dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(Rails.root + 'spec/files/import_datasets/occurrences/georeferencer_ids.tsv', 'text/plain'),
        description: 'Georeferencers, no refresh hooks'
      ).tap(&:stage)
      record = dataset.core_records.detect { |r| r.get_field_value(:occurrenceID) == 'names' }
      record.import
      expect(record.status).to eq('Imported')
      georeference = record.metadata.fetch('imported_objects').first.then { |type, data| type.classify.constantize.find(data.fetch('id')) }
        .collecting_event.georeferences.first
      expect([georeference.georeferencer_roles.count, georeference.internal_attributes.count, georeference.notes.count]).to eq([2, 1, 1])
    end

    it 'exports imported georeferencers and remarks instead of the importing user' do
      dwc_occurrence = imported_occurrence('names').set_dwc_occurrence
      expect(dwc_occurrence.georeferencedBy).to eq(imported_georeference('names').georeference_authors.map(&:cached).join(Export::Dwca::DELIMITER))
      expect(dwc_occurrence.georeferenceRemarks).to eq('Assumed distance by road')

      expect(imported_occurrence('none').set_dwc_occurrence.georeferencedBy).to be_nil
    end
  end

  context 'when importing existing determiner IDs' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping
      @determiner_a = FactoryBot.create(:valid_person, id: 812301, type: 'Person::Vetted')
      @determiner_b = FactoryBot.create(:valid_person, id: 812302)
      @determiner_org_a = FactoryBot.create(:valid_organization, id: 812301, name: 'Determiner Institute', alternate_name: 'Alternate Institute')
      @determiner_org_b = FactoryBot.create(:valid_organization, id: 812302)
      Otu.create!(id: 812300, name: 'Determiner import OTU')
      @determiner_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(Rails.root + 'spec/files/import_datasets/occurrences/determiner_ids.tsv', 'text/plain'),
        description: 'Existing determiners'
      ).tap(&:stage)
      @determiner_rows = @determiner_dataset.core_records.order(:id).to_h do |record|
        record.import
        [record.get_field_value(:occurrenceID), record]
      end

      @organization_name_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(Rails.root + 'spec/files/import_datasets/occurrences/determiner_ids.tsv', 'text/plain'),
        description: 'Organization name lookup',
        import_settings: { enable_organization_determiners: true, enable_organization_determiners_alt_name: true }
      ).tap(&:stage)
      @organization_name_rows = @organization_name_dataset.core_records.order(:id).filter_map do |record|
        name = record.get_field_value(:occurrenceID)
        if %w[organization fallback-organization fallback-alternate].include?(name)
          record.import
          [name, record]
        end
      end.to_h
      @determiner_a = Person.find(@determiner_a.id)
      @determiner_b = Person.find(@determiner_b.id)
      @determiner_occurrence_count = CollectionObject.count + FieldOccurrence.count
    end

    after(:all) { DatabaseCleaner.clean }

    def imported_determination(record)
      type, data = record.metadata.fetch('imported_objects').first
      type.classify.constantize.find(data.fetch('id')).taxon_determinations.first
    end

    def determiner_agents(name)
      imported_determination(@determiner_rows.fetch(name)).determiner_roles.order(:position).map(&:agent)
    end

    it 'recognizes the column and imports existing people and organizations without creating agents from names' do
      index = @determiner_rows['person'].send(:get_field_mapping, 'TW:TaxonDetermination:determiner_ids')
      expect(@determiner_dataset.core_records_mapped_fields).to include(index)
      expect(determiner_agents('person')).to eq([@determiner_a])
      expect(determiner_agents('organization')).to eq([@determiner_org_a])
      expect(Person.count).to eq(3) # Two existing people and the blank-ID person name fallback.
      expect(Organization.count).to eq(2)
    end

    it 'preserves mixed agent order and deduplicates by type and ID across case variants' do
      expect(determiner_agents('mixed')).to eq([@determiner_org_a, @determiner_b, @determiner_a])
      roles = imported_determination(@determiner_rows['mixed']).determiner_roles.order(:position)
      expect(roles.pluck(:position)).to eq([1, 2, 3])
    end

    it 'supports HumanObservation and retains identification dates and notes' do
      record = @determiner_rows['observation']
      expect(record.status).to eq('Imported')
      expect(determiner_agents('observation')).to eq([@determiner_a, @determiner_org_b])
      determination = imported_determination(record)
      expect([determination.year_made, determination.month_made, determination.day_made]).to eq([2024, 4, 3])
      expect(determination.notes.pluck(:text)).to eq(['Identification note'])
    end

    it 'uses explicit organization references regardless of name-lookup settings' do
      expect(@determiner_dataset.enable_organization_determiners?).to be_falsey
      expect(determiner_agents('organization')).to eq([@determiner_org_a])
      record = @organization_name_rows.fetch('organization')
      expect(record.status).to eq('Imported')
      expect(imported_determination(record).determiners_organization).to eq([@determiner_org_a])
    end

    it 'keeps name and organization lookup for blank references' do
      record = @determiner_rows['blank']
      expect(record.status).to eq('Imported'), record.metadata.inspect
      expect(determiner_agents('blank').first.last_name).to eq('Observer')
      %w[fallback-organization fallback-alternate].each do |name|
        record = @organization_name_rows.fetch(name)
        expect(record.status).to eq('Imported')
        expect(imported_determination(record).determiners_organization).to eq([@determiner_org_a])
      end
    end

    it 'keeps name parsing when the ID column is absent' do
      dataset = ImportDataset::DarwinCore::Occurrences.find(@determiner_dataset.id)
      dataset.metadata['core_headers'] = ['identifiedBy']
      record = DatasetRecord::DarwinCore::Occurrence.new(import_dataset: dataset)
      record.initialize_data_fields(['Jane Observer'])
      determiners = record.send(:parse_identification_class, nil).dig(:taxon_determination, :determiners)
      expect(determiners).to eq(determiner_agents('blank'))
    end

    it 'marks overridden identifiedBy cells ignored but keeps blank-ID name cells active' do
      %w[person organization mixed observation].each do |name|
        record = @determiner_rows.fetch(name)
        expect(record.ignored_fields).to include(record.send(:get_field_mapping, 'identifiedBy'))
      end
      record = @determiner_rows['blank']
      expect(record.ignored_fields).not_to include(record.send(:get_field_mapping, 'identifiedBy'))
    end

    it 'keeps identifiedBy active when a project attribute consumes it' do
      project = Project.find(Current.project_id)
      original_mapping = project.preferences['model_predicate_sets'].deep_dup
      predicate = FactoryBot.create(:valid_predicate, name: 'Verbatim identifier', uri: 'http://rs.tdwg.org/dwc/terms/identifiedBy')
      begin
        project.update!(model_predicate_sets: { 'CollectionObject' => [predicate.id] })
        dataset = ImportDataset::DarwinCore::Occurrences.create!(
          source: fixture_file_upload(Rails.root + 'spec/files/import_datasets/occurrences/determiner_ids.tsv', 'text/plain'),
          description: 'Determiner attribute mapping'
        ).tap(&:stage)
        record = dataset.core_records.detect { |r| r.get_field_value(:occurrenceID) == 'mapped' }
        record.import(dataset.dwc_data_attributes)
        expect(record.status).to eq('Imported')
        expect(record.ignored_fields).not_to include(record.send(:get_field_mapping, 'identifiedBy'))
        determination = imported_determination(record)
        expect(determination.determiners).to eq([@determiner_a])
        expect(determination.taxon_determination_object.internal_attributes.pluck(:value)).to eq(['Original identifier text'])
      ensure
        project.update!(model_predicate_sets: original_mapping)
      end
    end

    it 'reports invalid references on the ID column and rolls back partial imports' do
      invalid = @determiner_rows.select { |name, _| name.start_with?('invalid-') }.values
      expect(invalid.size).to eq(11)
      invalid.each do |record|
        expect(record.status).to eq('Errored')
        expect(record.metadata.dig('error_data', 'messages')).to have_key('TW:TaxonDetermination:determiner_ids')
        expect(record.metadata['imported_objects']).to be_nil
      end
      imported = @determiner_rows.values.count { |r| r.status == 'Imported' } + @organization_name_rows.size
      expect(@determiner_occurrence_count).to eq(imported)
    end
  end

  context 'when importing project-configured Darwin Core attributes' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping

      @predicates = %w[lifeStage behavior establishmentMeans associatedReferences substrate habitat reproductiveCondition].to_h do |term|
        [term, FactoryBot.create(:valid_predicate, name: term, uri: "http://rs.tdwg.org/dwc/terms/#{term}")]
      end
      Project.find(Current.project_id).update!(model_predicate_sets: {
        'CollectionObject' => @predicates.values_at('lifeStage', 'establishmentMeans', 'substrate', 'habitat', 'reproductiveCondition').map(&:id),
        'FieldOccurrence' => @predicates.values_at('behavior', 'establishmentMeans', 'reproductiveCondition').map(&:id),
        'CollectingEvent' => @predicates.values_at('associatedReferences', 'substrate').map(&:id)
      })

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(
          Rails.root + 'spec/files/import_datasets/occurrences/project_dwc_attributes.tsv', 'text/plain'
        ),
        description: 'Project Darwin Core predicates'
      ).tap(&:stage)
      @results = @import_dataset.import(5000, 100)
    end

    after(:all) { DatabaseCleaner.clean }

    it 'imports both record types' do
      expect(@results.map(&:status)).to eq(%w[Imported Imported])
    end

    it 'recognizes columns mapped only to FieldOccurrence at the dataset level' do
      index = @results.first.send(:get_field_mapping, 'behavior')
      expect(@import_dataset.core_records_mapped_fields).to include(index)
    end

    it 'saves only FieldOccurrence predicates on HumanObservation records' do
      expect(FieldOccurrence.first.internal_attributes.pluck(:controlled_vocabulary_term_id, :value)).to contain_exactly(
        [@predicates['behavior'].id, 'feeding'],
        [@predicates['establishmentMeans'].id, 'native']
      )
    end

    it 'saves only CollectionObject predicates on specimen records' do
      expect(CollectionObject.first.internal_attributes.pluck(:controlled_vocabulary_term_id, :value)).to contain_exactly(
        [@predicates['lifeStage'].id, 'adult'],
        [@predicates['establishmentMeans'].id, 'native'],
        [@predicates['substrate'].id, 'rock'],
        [@predicates['habitat'].id, 'forest']
      )
    end

    it 'saves CollectingEvent predicates for either record type' do
      [FieldOccurrence.first, CollectionObject.first].each do |occurrence|
        expect(occurrence.collecting_event.internal_attributes.pluck(:controlled_vocabulary_term_id, :value)).to contain_exactly(
          [@predicates['associatedReferences'].id, 'event reference'],
          [@predicates['substrate'].id, 'rock']
        )
      end
    end

    it 'flags only unused model-specific columns as ignored for each row' do
      human_row, specimen_row = @results
      expect(human_row.ignored_fields).to contain_exactly(human_row.send(:get_field_mapping, 'lifeStage'))
      expect(specimen_row.ignored_fields).to contain_exactly(specimen_row.send(:get_field_mapping, 'behavior'))
    end

    it 'keeps built-in handling when a predicate belongs only to the other model' do
      expect(FieldOccurrence.first.collecting_event.verbatim_habitat).to eq('forest')
    end

    it 'does not create attributes for blank values' do
      expect(InternalAttribute.where(predicate: @predicates['reproductiveCondition'])).not_to exist
    end
  end

  context 'when project Darwin Core mappings omit target models' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping
      predicate = FactoryBot.create(:valid_predicate, name: 'Life stage', uri: 'http://rs.tdwg.org/dwc/terms/lifeStage')
      Project.find(Current.project_id).update!(model_predicate_sets: { 'CollectionObject' => [predicate.id] })
      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(
          Rails.root + 'spec/files/import_datasets/occurrences/project_dwc_attributes.tsv', 'text/plain'
        ),
        description: 'Missing target mappings'
      ).tap(&:stage)
      @results = @import_dataset.import(5000, 100)
    end

    after(:all) { DatabaseCleaner.clean }

    it 'imports without requiring FieldOccurrence or CollectingEvent mappings' do
      expect(@results.map(&:status)).to eq(%w[Imported Imported])
      expect(FieldOccurrence.first.internal_attributes).to be_empty
      expect(CollectionObject.first.internal_attributes.pluck(:value)).to contain_exactly('adult')
      expect(@results.first.ignored_fields).to include(@results.first.send(:get_field_mapping, 'lifeStage'))
    end
  end

  context 'when importing HumanObservation occurrences' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping

      FactoryBot.create(:valid_namespace, short_name: 'INAT-RECORD')
      FactoryBot.create(:valid_namespace, short_name: 'INAT-CATALOG')

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(
          Rails.root + 'spec/files/import_datasets/occurrences/human_observation.tsv',
          'text/plain'
        ),
        description: 'Human observations'
      ).tap(&:stage)

      @results = @import_dataset.import(5000, 100)
    end

    after(:all) { DatabaseCleaner.clean }

    it 'imports canonical and GBIF-style basisOfRecord values' do
      expect(@results.map(&:status)).to eq(%w[Imported Imported])
    end

    it 'allows Event as the type for a HumanObservation' do
      expect(@results.first.status).to eq('Imported')
    end

    it 'creates FieldOccurrences instead of CollectionObjects' do
      expect(FieldOccurrence.count).to eq(2)
      expect(CollectionObject.count).to eq(0)
    end

    it 'uses individualCount as the FieldOccurrence total without creating a Lot' do
      expect(FieldOccurrence.order(:id).pluck(:total)).to eq([3, 1])
      expect(Lot.count).to eq(0)
    end

    it 'attaches the collecting event and taxon determination' do
      field_occurrence = FieldOccurrence.order(:id).first

      expect(field_occurrence.collecting_event.start_date_year).to eq(2024)
      expect(field_occurrence.collecting_event.verbatim_collectors).to eq('Jane Observer')
      expect(field_occurrence.collecting_event.collectors.count).to eq(1)
      expect(field_occurrence.current_otu.taxon_name.cached).to eq('Orotettix andeanus')
    end

    it 'attaches occurrence, catalog, and record identifiers to the FieldOccurrence' do
      field_occurrence = FieldOccurrence.order(:id).first

      expect(field_occurrence.identifiers.find_by(type: 'Identifier::Local::Import::Dwc').identifier).to eq('inat-observation-1')
      expect(field_occurrence.identifiers.find_by(type: 'Identifier::Local::CatalogNumber').identifier).to eq('catalog-1')
      expect(field_occurrence.identifiers.find_by(type: 'Identifier::Local::RecordNumber').identifier).to eq('record-1')
    end

    it 'maps occurrence remarks to a FieldOccurrence note' do
      expect(FieldOccurrence.order(:id).first.notes.pluck(:text)).to contain_exactly('Observed alive')
    end

    it 'ignores institutionCode rather than resolving a repository' do
      expect(@results.first.send(:ignored_fields)).to include(
        @results.first.send(:get_field_mapping, 'institutionCode')
      )
    end

    it 'retains institutionCode for catalog number namespace mapping' do
      expect(@import_dataset.metadata['catalog_numbers_namespaces']).to include(
        [['iNaturalist', nil], nil]
      )
    end

    it 'records the imported FieldOccurrence in row metadata' do
      expect(@results.first.metadata.dig('imported_objects', 'field_occurrence', 'id')).to eq(FieldOccurrence.order(:id).first.id)
    end

    it 'indexes the FieldOccurrence as a HumanObservation' do
      dwc_occurrence = FieldOccurrence.order(:id).first.set_dwc_occurrence

      expect(dwc_occurrence.basisOfRecord).to eq('HumanObservation')
      expect(dwc_occurrence.dwc_occurrence_object_type).to eq('FieldOccurrence')
    end
  end

  context 'when HumanObservation input contains unsupported physical-object data' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(
          Rails.root + 'spec/files/import_datasets/occurrences/human_observation_errors.tsv',
          'text/plain'
        ),
        description: 'Unsupported observation data'
      ).tap(&:stage)

      @results = @import_dataset.import(5000, 100)
    end

    after(:all) { DatabaseCleaner.clean }

    it 'continues to reject MachineObservation' do
      expect(@results.first.status).to eq('Errored')
      expect(@results.first.metadata.dig('error_data', 'messages', 'basisOfRecord')).to be_present
    end

    it 'reports preparations as an importer error' do
      expect(@results.second.status).to eq('Errored')
      expect(@results.second.metadata.dig('error_data', 'messages', 'preparations')).to include(
        'is not supported for HumanObservation'
      )
    end

    it 'reports typeStatus as an importer error' do
      expect(@results.third.status).to eq('Errored')
      expect(@results.third.metadata.dig('error_data', 'messages', 'typeStatus')).to include(
        'requires a physical CollectionObject'
      )
    end
  end

  context 'when HumanObservations have duplicate catalog numbers' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping
      FactoryBot.create(:valid_namespace, short_name: 'INAT-CATALOG')

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(
          Rails.root + 'spec/files/import_datasets/occurrences/human_observation_duplicate_catalog_number.tsv',
          'text/plain'
        ),
        description: 'Duplicate observation catalog numbers'
      ).tap(&:stage)

      @results = @import_dataset.import(5000, 100)
    end

    after(:all) { DatabaseCleaner.clean }

    it 'errors instead of containerizing the second FieldOccurrence' do
      expect(@results.map(&:status)).to eq(%w[Imported Errored])
      expect(@results.second.metadata.dig('error_data', 'messages', 'catalogNumber')).to include(
        'Is already in use; FieldOccurrences can not be containerized'
      )
      expect(FieldOccurrence.count).to eq(1)
    end
  end

  context 'when importing model-specific custom fields' do
    before :all do
      DatabaseCleaner.start
      init_housekeeping
      FactoryBot.create(:valid_predicate, name: 'Custom attribute')
      FactoryBot.create(:valid_keyword, name: 'Custom tag')

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload(
          Rails.root + 'spec/files/import_datasets/occurrences/model_specific_custom_fields.tsv',
          'text/plain'
        ),
        description: 'Model-specific custom fields'
      ).tap(&:stage)

      @results = @import_dataset.import(5000, 100)
    end

    after(:all) { DatabaseCleaner.clean }

    it 'imports both occurrence types' do
      expect(@results.map(&:status)).to eq(%w[Imported Imported])
    end

    it 'maps TW:FieldOccurrence attributes, data attributes, and tags only to HumanObservation' do
      field_occurrence = FieldOccurrence.first

      expect(field_occurrence.total).to eq(4)
      expect(field_occurrence.internal_attributes.pluck(:value)).to contain_exactly('observation value')
      expect(field_occurrence.keywords.pluck(:name)).to contain_exactly('Custom tag')
    end

    it 'maps TW:CollectionObject attributes, data attributes, and tags only to physical occurrences' do
      specimen = Specimen.first

      expect(specimen.total).to eq(1)
      expect(specimen.buffered_determinations).to eq('physical label')
      expect(specimen.internal_attributes.pluck(:value)).to contain_exactly('specimen value')
      expect(specimen.keywords.pluck(:name)).to contain_exactly('Custom tag')
    end

    it 'marks the opposite model field groups ignored for each row' do
      human_row, specimen_row = @results
      collection_object_field = human_row.send(:get_field_mapping, 'TW:CollectionObject:buffered_determinations')
      field_occurrence_field = specimen_row.send(:get_field_mapping, 'TW:FieldOccurrence:total')

      expect(human_row.send(:ignored_fields)).to include(collection_object_field)
      expect(human_row.send(:ignored_fields)).not_to include(field_occurrence_field)
      expect(specimen_row.send(:ignored_fields)).to include(field_occurrence_field)
      expect(specimen_row.send(:ignored_fields)).not_to include(collection_object_field)
    end
  end

  context 'when working with date fields' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/verbatim_field_number.tsv'), 'text/plain'),
        description: 'Testing dates'
      ).tap { |i| i.stage }

      namespace = FactoryBot.create(:valid_namespace, short_name: 'ABC')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'sets verbatim_field_number 1' do
      expect(CollectingEvent.first.verbatim_field_number).to eq('X-1')
    end

    it 'sets verbatim_field_number 2' do
      expect(CollectingEvent.second.verbatim_field_number).to eq(nil)
    end

    it 'sets verbatim_field_number 3' do
      expect(CollectingEvent.last.verbatim_field_number).to eq('DEF123')
    end
  end

  context 'when working with date fields' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/dates/event_dates.tsv'), 'text/plain'),
        description: 'Testing dates'
      ).tap { |i| i.stage }
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'sets verbatim_date' do
      expect(CollectingEvent.first.verbatim_date).to eq('11-99-1000')
    end

    it 'expands to parsed dates' do
      expect(CollectingEvent.second.start_date_year).to eq(2020)
    end

    it 'sets date in both places when identical' do
      expect(CollectingEvent.third.start_date_year).to eq(2020)
      expect(CollectingEvent.third.verbatim_date).to eq('2020-10-2')
    end

    it 'errors on bad dates' do
      expect(results.last.status).to eq('Errored')
    end
  end

  context 'when importing a single occurrence in a text file' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/dwca_occurrences.txt'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(1)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates a collection object' do
      expect(Specimen.all.count).to eq(1)
    end

    it 'creates a genus protonym' do
      expect(TaxonName.find_by(name: 'Orotettix')).to be_an_is_protonym
    end
    it 'creates a species protonym' do
      expect(TaxonName.find_by(name: 'andeanus')).to be_an_is_protonym
    end

    it 'creates a taxon name combination' do
      expect(TaxonName.find_by(cached: 'Orotettix andeanus').parent).to eq(TaxonName.find_by(name: 'Orotettix'))
    end

    it 'creates an occurrenceID value' do
      Identifier::Local::Import::Dwc.find_by_identifier('0d66a0ee-7594-597b-9aa1-ac763591548b')
    end

    it "creates a 'namespaced' identifier" do
      expect(Identifier::Local.all.count).to eq(1)
    end

    it 'creates a taxonDetermination' do
      expect(TaxonDetermination.all.count).to eq(1)
    end
  end


  context 'when importing recordNumbers with namespace column' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/recordNumber_namespaced.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace = FactoryBot.create(:valid_namespace, short_name: 'ABC')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(3)
      expect(results.first.status).to eq('Imported')
    end

    it "creates a 'namespaced' identifier" do
      expect(Identifier::Local::RecordNumber.all.count).to eq(3)
    end
  end

  # TODO: Check that `TW:CollectingEvent:verbatim_locality' alone will create a CE (see tsv)
  context 'when importing fieldNumbers with namespace column' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/fieldNumber_namespaced.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace = FactoryBot.create(:valid_namespace, short_name: 'ABC')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(3)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates collecting events' do
      expect(CollectingEvent.all.size).to eq(2)
    end

    it "creates a 'namespaced' identifier" do
      expect(Identifier::Local::FieldNumber.all.count).to eq(2)
    end

    it 'attached FieldNumber to CollectingEvent' do
      expect(Identifier::Local::FieldNumber.first.identifier_object).to be_kind_of(CollectingEvent)
    end

    it 'does not populate verbatim_field_number by default' do
      expect(CollectingEvent.first.verbatim_field_number).to eq(nil)
    end
  end

  # TODO: Check that `TW:CollectingEvent:verbatim_locality' alone will create a CE (see tsv)
  context 'when importing eventID with namespace column' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/eventID_namespaced.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace = FactoryBot.create(:valid_namespace, short_name: 'DEF')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(2)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates collecting events' do
      expect(CollectingEvent.all.size).to eq(1) # Unique by eventID, properties ignored (at least this spec is written as if they are)
    end

    it 'does not use a universal namespace' do
      expect(Identifier::Local::Event.first.namespace.short_name).to eq('DEF')
    end

    it 'attached FieldNumber to CollectingEvent' do
      expect(Identifier::Local::Event.first.identifier_object).to be_kind_of(CollectingEvent)
    end

    it 'does not populate verbatim_field_number by default' do
      expect(CollectingEvent.first.verbatim_field_number).to eq(nil)
    end

  end

  # TODO: Check that Namespace column names are correctly written out in tsv
  context 'when importing with duplicate recordNumber' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/duplicate_recordNumber.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace1 = FactoryBot.create(:valid_namespace, short_name: 'ABC')
      namespace2 = FactoryBot.create(:valid_namespace, short_name: 'DEF')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates the records' do
      expect(results.select { |r| r.status == 'Imported'}).to_not be_empty
    end

    it 'no record errors' do
      expect(results.select { |r| r.status == 'Errored'}).to be_empty
    end

    it 'creates collection objects' do
      expect(Specimen.all.size).to eq(2)
    end

    it 'creates a single CatalogNumber' do
      expect(Identifier::Local::CatalogNumber.all.size).to eq(1)
    end

    it 'creates the first recordNumber' do
      expect(Identifier::Local::RecordNumber.all.size).to eq(2)
    end
  end

  # TODO: Check that `TW:CollectingEvent:verbatim_locality' alone will create a CE (see tsv)
  context 'when importing eventID with namespace column' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/eventID_namespaced.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace = FactoryBot.create(:valid_namespace, short_name: 'DEF')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(2)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates collecting events' do
      expect(CollectingEvent.all.size).to eq(1) # Unique by eventID, properties ignored (at least this spec is written as if they are)
    end

    it 'does not use a universal namespace' do
      expect(Identifier::Local::Event.first.namespace.short_name).to eq('DEF')
    end

    it 'attached FieldNumber to CollectingEvent' do
      expect(Identifier::Local::Event.first.identifier_object).to be_kind_of(CollectingEvent)
    end

    it 'does not populate verbatim_field_number by default' do
      expect(CollectingEvent.first.verbatim_field_number).to eq(nil)
    end
  end

  context 'when importing virtualCatalogNumber and unique RecordNumber' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/catalogNumber_virtual_recordNumber_unique.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace1 = FactoryBot.create(:valid_namespace, short_name: 'ABC')
      namespace2 = FactoryBot.create(:valid_namespace, short_name: 'DEF')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(2)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates 1 catalog number' do
      expect(Identifier::Local::CatalogNumber.all.count).to eq(1)
    end

    it 'virtualizes the container' do
      expect(Identifier::Local::CatalogNumber.first.identifier_object).to be_kind_of(Container::Virtual)
    end

    it 'creates 2 record numbers' do
      expect(Identifier::Local::RecordNumber.all.count).to eq(2)
    end
  end

  context 'when importing namespaced catalogNumber' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/catalogNumber_namespaced.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace = FactoryBot.create(:valid_namespace, short_name: 'ABC')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(3)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates catalog numbers' do
      expect(Identifier::Local::CatalogNumber.all.count).to eq(3)
    end

    it 'references the namespace' do
      expect(Identifier::Local::CatalogNumber.first.namespace.short_name).to eq('ABC')
    end
  end

  # Somewhat redundant but
  # TODO: check namespace column header format
  context 'when importing namespaced catalogNumber and recordNumber' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/catalogNumber_and_recordNumber_namespaced.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace1 = FactoryBot.create(:valid_namespace, short_name: 'ABC')
      namespace2 = FactoryBot.create(:valid_namespace, short_name: 'DEF')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.length).to eq(3)
      expect(results.first.status).to eq('Imported')
    end

    it 'creates catalog numbers' do
      expect(Identifier::Local::CatalogNumber.all.count).to eq(3)
    end

    it 'creates record numbers' do
      expect(Identifier::Local::RecordNumber.all.count).to eq(2) # Is correct
    end
  end

  # TODO: review column header format
  context 'when importing missmatched fieldNumber and eventID' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/fieldNumber_and_eventID_missmatched.tsv'), 'text/plain'),
        description: 'Testing'
      ).tap { |i| i.stage }

      namespace1 = FactoryBot.create(:valid_namespace, short_name: 'ABC')
      namespace2 = FactoryBot.create(:valid_namespace, short_name: 'DEF')
    end

    after :all do
      DatabaseCleaner.clean
    end

    let!(:results) { @import_dataset.import(5000, 100) }

    it 'creates a new record' do
      expect(results.map(&:status)).to eq(['Imported', 'Errored'])
    end

    it 'creates FieldNumber' do
      expect(Identifier::Local::FieldNumber.all.count).to eq(1)
    end

    it 'creates Event' do
      expect(Identifier::Local::Event.all.count).to eq(1)
    end

    it 'fails second record' do
      expect(results.last.status).to eq('Errored')
    end
  end

  context 'when not supplying custom namespaces for occurrenceID nor eventID' do
    before(:all) do

      init_housekeeping

      DatabaseCleaner.start
      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/identifiers/auto_created_namespaces.tsv'), 'text/plain'),
        description: 'occurrenceID and eventID namespaces test'
      ).tap { |i| i.stage }
      @imported = 3.times.map { @import_dataset.reload.import(5000, 1) }.flatten # WARN: Importing one at a time is deliberate
    end

    after :all do
      DatabaseCleaner.clean
    end

    let(:collection_objects) do
      @imported.map { |r| CollectionObject.find(r.metadata.dig('imported_objects', 'collection_object', 'id')) }
    end

    let(:core_id_namespaces) { Namespace.where("name ILIKE 'occurrenceID namespace for%'") }
    let(:event_id_namespaces) { Namespace.where("name ILIKE 'eventID namespace for%'") }
    let(:occurrence_id_identifiers) do
      Identifier::Local::Import::Dwc.where(identifier: (1..3).map { |n| "occurrence-#{n}"})
    end

    let(:event_id_identifiers) {  Identifier::Local::Event.where(identifier: (1..3).map { |n| "event-#{n}"}) }

    it 'creates one collection object per record' do
      expect(collection_objects.count).to eq(3)
    end

    it 'creates ONE namespace for occurrenceID' do
      expect(core_id_namespaces.count).to eq(1)
    end

    it 'creates ONE namespace for eventID' do
      expect(event_id_namespaces.count).to eq(1)
    end

    it 'creates the occurrenceID identifiers' do
      expect(occurrence_id_identifiers.count).to eq(3)
    end

    it 'creates the eventID identifiers' do
      expect(event_id_identifiers.count).to eq(2)
    end
  end

  context 'when importing an occurrence that is missing an intermediate protonym' do
    before :all do

      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/intermediate_protonym.tsv'), 'text/plain'),
        description: 'Missing Ancestor Protonym',
        import_settings: { 'restrict_to_existing_nomenclature' => true}
      ).tap { |i| i.stage }

      kingdom = Protonym.create!(parent: @root, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ponerinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Ponerini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Bothroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      species = Protonym.create!(parent: genus, name: 'cambouei', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.first.status).to eq('Imported')
    end

    it 'does not create any new protonyms' do
      expect(TaxonName.where(name: 'Bothroponera').count).to eq(1)
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when import an occurrence with a type material' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/type_material/type_material.tsv'), 'text/plain'),
        description: 'Type Material',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true }
      ).tap { |i| i.stage }

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ponerinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Ponerini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Bothroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      Protonym.create!(parent: genus, name: 'cambouei', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      g_pachycondyla = Protonym.create!(parent: tribe, name: 'Pachycondyla', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_euponera = Protonym.create!(parent: tribe, name: 'Euponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      s_agnivo = Protonym.create!(parent: g_euponera, name: 'agnivo', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      # Create original combination relationship
      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_pachycondyla, object_taxon_name: s_agnivo)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import both records without failing' do
      expect(results.length).to eq(2)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'does not create any new protonyms' do
      expect(TaxonName.where(name: 'Bothroponera').count).to eq(1)
      expect(TaxonName.where(name: 'Euponera').count).to eq(1)
      expect(TaxonName.where(name: 'agnivo').count).to eq(1)
      expect(TaxonName.where(name: 'cambouei').count).to eq(1)
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 2
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when import an occurrence with a type material matching a synonym of the current taxon name' do
    # TODO: Verify typeStatus prioritize selected/created nomenclature instead of searching everywhere
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/type_material/typeStatus_original_misspelling.tsv'), 'text/plain'),
        description: 'Type Material Synonym',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true }
      ).tap { |i| i.stage }

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Myrmicinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_aphaenogaster = Protonym.create!(parent: subfamily, name: 'Aphaenogaster', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_ceratopheidole = Protonym.create!(parent: subfamily, name: 'Ceratopheidole', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      s_depressa = Protonym.create!(parent: g_aphaenogaster, name: 'depressa', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_perganderi = Protonym.create!(parent: g_aphaenogaster, name: 'perganderi', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_pergandei = Protonym.create!(parent: g_aphaenogaster, name: 'pergandei', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)


      # Create original combination relationship for misspelling and correct spelling
      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_ceratopheidole, object_taxon_name: s_perganderi)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_perganderi, object_taxon_name: s_perganderi)

      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_ceratopheidole, object_taxon_name: s_pergandei)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_pergandei, object_taxon_name: s_pergandei)

      # Create misspelling relationship with correct spelling
      TaxonNameRelationship::Iczn::Invalidating::Usage::IncorrectOriginalSpelling.create!(subject_taxon_name: s_perganderi, object_taxon_name: s_pergandei)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:s_pergandei) { TaxonName.find_by_name('pergandei') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end

    it 'should have the correct spelling in the type material' do
      expect(TypeMaterial.first.protonym).to eq s_pergandei
    end

    after :all do
      DatabaseCleaner.clean
    end
  end


  context 'when importing an occurrence with a type material matching a misspelling of an obsolete combination of the current taxon name' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/type_material/typeStatus_combination_misspelling.tsv'), 'text/plain'),
        description: 'Type Material Obsolete Combination Misspelling',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true }
      ).tap { |i| i.stage }

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ectatomminae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_heteroponera = Protonym.create!(parent: subfamily, name: 'Heteroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_ectatomma = Protonym.create!(parent: subfamily, name: 'Ectatomma', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      s_brounii = Protonym.create!(parent: g_heteroponera, name: 'brounii', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_brownii = Protonym.create!(parent: g_heteroponera, name: 'brownii', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      # Create original combination relationship for misspelling and correct spelling
      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_ectatomma, object_taxon_name: s_brownii)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_brownii, object_taxon_name: s_brownii)

      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_ectatomma, object_taxon_name: s_brounii)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_brounii, object_taxon_name: s_brounii)

      # Create misspelling relationship with correct spelling
      TaxonNameRelationship::Iczn::Invalidating::Usage::IncorrectOriginalSpelling.create!(subject_taxon_name: s_brownii, object_taxon_name: s_brounii)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:s_brounii) { TaxonName.find_by_name('brounii') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end

    it 'should have the correct spelling in the type material' do
      expect(TypeMaterial.first.protonym).to eq s_brounii
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when importing an occurrence with a type material matching a misspelling of a synonym of the current taxon name' do
    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv(
        'type_material/typeStatus_synonym_misspelling.tsv',
        import_settings: {
          'restrict_to_existing_nomenclature' => true,
          'require_type_material_success' => true })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Dorylinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_liponera = Protonym.create!(parent: subfamily, name: 'Liponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_cerapachys = Protonym.create!(parent: subfamily, name: 'Cerapachys', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)

      s_mayri = Protonym.create!(parent: g_liponera, name: 'mayri', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_brachynoda = Protonym.create!(parent: g_liponera, name: 'brachynoda', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      TaxonNameClassification::Latinized::PartOfSpeech::Adjective.create!(taxon_name_id: s_brachynoda.id)
      s_brachynoda.send(:set_cached)

      s_brachinoda = Protonym.create!(parent: g_liponera, name: 'brachinoda', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      # Create original combination relationship for misspelling and correct spelling
      s_mayri.original_genus = g_cerapachys
      s_mayri.original_species = s_mayri

      s_brachynoda.original_genus = g_cerapachys
      s_brachynoda.original_species = s_mayri
      s_brachynoda.original_subspecies = s_brachynoda

      s_brachinoda.original_genus = g_cerapachys
      s_brachinoda.original_species = s_mayri
      s_brachinoda.original_subspecies = s_brachinoda

      # Create misspelling relationship with correct spelling
      TaxonNameRelationship::Iczn::Invalidating::Usage::IncorrectOriginalSpelling.create!(subject_taxon_name: s_brachinoda, object_taxon_name: s_brachynoda)

      # Add synonym relationship
      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: s_brachynoda, object_taxon_name: s_mayri)

      @imported = @import_dataset.import(5000, 100)

    end

    let!(:results) { @imported }
    let!(:s_brachynoda) { TaxonName.find_by_name('brachynoda') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end

    it 'should have the correct spelling in the type material' do
      expect(TypeMaterial.first.protonym).to eq s_brachynoda
    end

    after :all do
      DatabaseCleaner.clean
    end
  end


  context 'when importing an occurrence with a type material matching a subsequent combination of the current taxon name' do
    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv(
        'type_material/typeStatus_subsequent_combination.tsv',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Dorylinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_liponera = Protonym.create!(parent: subfamily, name: 'Liponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_cerapachys = Protonym.create!(parent: subfamily, name: 'Cerapachys', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)

      s_mayri = Protonym.create!(parent: g_liponera, name: 'mayri', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_brachynoda = Protonym.create!(parent: g_liponera, name: 'brachynoda', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      TaxonNameClassification::Latinized::PartOfSpeech::Adjective.create!(taxon_name_id: s_brachynoda.id)
      s_brachynoda.send(:set_cached)

      # Create original combination relationship for misspelling and correct spelling
      s_mayri.original_genus = g_cerapachys
      s_mayri.original_species = s_mayri

      s_brachynoda.original_genus = g_cerapachys
      s_brachynoda.original_species = s_mayri
      s_brachynoda.original_subspecies = s_brachynoda

      # Add synonym relationship
      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: s_brachynoda, object_taxon_name: s_mayri)

      # Add subsequent combination
      Combination.create(genus: g_liponera, species: s_mayri, subspecies: s_brachynoda)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:s_brachynoda) { TaxonName.find_by_name('brachynoda') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end

    it 'should have the correct spelling in the type material' do
      expect(TypeMaterial.first.protonym).to eq s_brachynoda
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when importing an occurrence with a type material without subgenus' do
    # This test is for when the original combination has a subgenus, but none is provided in the typeStatus field

    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/type_material/typeStatus_wildcard_subgenus.tsv'), 'text/plain'),
        description: 'Type Material Wildcard Subgenus',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true }
      ).tap { |i| i.stage }

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ectatomminae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_heteroponera = Protonym.create!(parent: subfamily, name: 'Heteroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_ectatomma = Protonym.create!(parent: subfamily, name: 'Ectatomma', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_acanthoponera = Protonym.create!(parent: g_ectatomma, name: 'Acanthoponera', rank_class: Ranks.lookup(:iczn, :subgenus), also_create_otu: true)
      s_brounii = Protonym.create!(parent: g_heteroponera, name: 'brounii', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      s_brounii.original_genus = g_ectatomma
      s_brounii.original_subgenus = g_acanthoponera
      s_brounii.original_species = s_brounii

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:s_brounii) { TaxonName.find_by_name('brounii') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end

    it 'should have the correct spelling in the type material' do
      expect(TypeMaterial.first.protonym).to eq s_brounii
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when importing an occurrence with a type material that is an unresolved homonym' do
    # When the name is an unresolved homonym, but scientificNameAuthorship can differentiate the homonyms
    # and the typeStatus is an exact match for scientificName, it should be possible to create the typeMaterial

    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/type_material/typeStatus_unresolved_homonym.tsv'), 'text/plain'),
        description: 'Type Material Homonym',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true }
      ).tap { |i| i.stage }


      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Formicinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_camponotus = Protonym.create!(parent: subfamily, name: 'Camponotus', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_dendromyrmex = Protonym.create!(parent: g_camponotus, name: 'Dendromyrmex', rank_class: Ranks.lookup(:iczn, :subgenus), also_create_otu: true)
      g_karavaievia = Protonym.create!(parent: g_camponotus, name: 'Karavaievia', rank_class: Ranks.lookup(:iczn, :subgenus), also_create_otu: true)

      s_nigripes_dumpert = Protonym.create!(parent: g_karavaievia, name: 'nigripes', rank_class: Ranks.lookup(:iczn, :species),
                                            verbatim_author: 'Dumpert', year_of_publication: 1995, also_create_otu: true)

      s_nidulans = Protonym.create!(parent: g_camponotus, name: 'nidulans', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_nigripes_wheeler = Protonym.create!(parent: g_dendromyrmex, name: 'nigripes', rank_class: Ranks.lookup(:iczn, :species),
                                            verbatim_author: 'Wheeler', year_of_publication: 1916, also_create_otu: true)

      s_nigripes_wheeler.original_genus = g_dendromyrmex
      s_nigripes_wheeler.original_species = s_nidulans
      s_nigripes_wheeler.original_subspecies = s_nigripes_wheeler

      s_nigripes_dumpert.original_genus = g_camponotus
      s_nigripes_dumpert.original_species = s_nigripes_dumpert

      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: s_nigripes_wheeler, object_taxon_name: s_nidulans)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:s_nigripes_wheeler) { TaxonName.find_by(name: 'nigripes', cached_author_year: '(Wheeler, 1916)') }
    let!(:s_nigripes_dumpert) { TaxonName.find_by(name: 'nigripes', cached_author_year: 'Dumpert, 1995') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end

    it 'should have the correct spelling in the type material' do
      expect(TypeMaterial.first.protonym).to eq s_nigripes_dumpert
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when importing an occurrence with a type material that is a resolved homonym' do

    before :all do
      @import_dataset = prepare_occurrence_tsv(
        'type_material/type_material_homonym.tsv',
        import_settings: {
          'restrict_to_existing_nomenclature' => true,
          'require_type_material_success' => true }
      )

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Formicinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_camponotus = Protonym.create!(parent: subfamily, name: 'Camponotus', rank_class: Ranks.lookup(:iczn, :genus))
      g_formica = Protonym.create!(parent: subfamily, name: 'Formica', rank_class: Ranks.lookup(:iczn, :genus))
      g_atta = Protonym.create!(parent: family, name: 'Atta', rank_class: Ranks.lookup(:iczn, :genus))

      g_tanaemyrmex = Protonym.create!(parent: g_camponotus, name: 'Tanaemyrmex', rank_class: Ranks.lookup(:iczn, :subgenus))

      # Camponotus (Tanaemyrmex) fervens (Smith, 1857) is a homonym replaced by Camponotus (Tanaemyrmex) fervidus Donisthorpe, 1943
      s_fervens_smith = Protonym.create!(parent: g_tanaemyrmex, name: 'fervens', rank_class: Ranks.lookup(:iczn, :species),
                                         verbatim_author: 'Smith', year_of_publication: 1857, also_create_otu: true)
      s_fervens_smith.original_genus = g_formica
      s_fervens_smith.original_species = s_fervens_smith

      s_fervidus =  Protonym.create!(parent: g_tanaemyrmex, name: 'fervidus', rank_class: Ranks.lookup(:iczn, :species),
                                     verbatim_author: 'Donisthorpe', year_of_publication: 1943, also_create_otu: true)
      s_fervidus.original_genus = g_camponotus
      s_fervidus.original_subgenus = g_tanaemyrmex
      s_fervidus.original_species = s_fervidus
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Objective::ReplacedHomonym.create!(subject_taxon_name: s_fervens_smith, object_taxon_name: s_fervidus)


      # Atta fervens (Drury, 1782) [originally Formica fervens] is a synonym of Atta cephalotes
      s_fervens_drury = Protonym.create!(parent: g_atta, name: 'fervens', rank_class: Ranks.lookup(:iczn, :species),
                                         verbatim_author: 'Drury', year_of_publication: 1782, also_create_otu: true)
      s_fervens_drury.original_genus = g_formica
      s_fervens_drury.original_species = s_fervens_drury


      s_cephalotes = Protonym.create!(parent: g_atta, name: 'cephalotes', rank_class: Ranks.lookup(:iczn, :species),
                                      verbatim_author: 'Linnaeus', year_of_publication: 1758, also_create_otu: true)


      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: s_fervens_drury, object_taxon_name: s_cephalotes)

      @imported = @import_dataset.import(5000, 100)
    end

    after :all do
      DatabaseCleaner.clean
    end

    let(:results) {@imported}

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
    end
  end

  context 'when importing an occurrence with a type material and no type type provided' do
    # typeStatus is just the name, with no "...type of" preceding it, but the name isn't an exact match for the scientificName
    # This should raise an error

    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/type_material/typeStatus_bad_type.tsv'), 'text/plain'),
        description: 'bad type material',
        import_settings: { 'restrict_to_existing_nomenclature' => true,
                           'require_type_material_success' => true }
      ).tap { |i| i.stage }


      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Dolichoderinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_forelius = Protonym.create!(parent: subfamily, name: 'Forelius', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      g_iridomyrmex = Protonym.create!(parent: subfamily, name: 'Iridomyrmex', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)

      s_breviscapus = Protonym.create!(parent: g_forelius, name: 'breviscapus', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      s_mccooki = Protonym.create!(parent: g_forelius, name: 'mccooki', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      # should be obscurata, adjective
      s_obscurata = Protonym.create!(parent: g_forelius, name: 'obscuratus', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_iridomyrmex, object_taxon_name: s_mccooki)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_mccooki, object_taxon_name: s_mccooki)

      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_iridomyrmex, object_taxon_name: s_breviscapus)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_mccooki, object_taxon_name: s_breviscapus)
      TaxonNameRelationship::OriginalCombination::OriginalSubspecies.create!(subject_taxon_name: s_breviscapus, object_taxon_name: s_breviscapus)

      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_iridomyrmex, object_taxon_name: s_obscurata)
      TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s_breviscapus, object_taxon_name: s_obscurata)
      TaxonNameRelationship::OriginalCombination::OriginalSubspecies.create!(subject_taxon_name: s_obscurata, object_taxon_name: s_obscurata)

      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: s_obscurata, object_taxon_name: s_breviscapus)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:s_breviscapus) { TaxonName.find_by(name: 'breviscapus') }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Errored'))
    end

    it "should report the row's error as unprocessable typeStatus information" do
      expect(results.first.metadata['error_data']['messages']['typeStatus'].first).to match(/Unprocessable typeStatus information/)
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when importing a specimen with missing intermediate ranks that needs an OTU created' do
    before :all do
      DatabaseCleaner.start

      init_housekeeping

      @import_dataset = ImportDataset::DarwinCore::Occurrences.create!(
        source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/otus/create_otu.tsv'), 'text/plain'),
        description: 'create otu',
        import_settings: { 'restrict_to_existing_nomenclature' => false }
      ).tap { |i| i.stage }

      kingdom = Protonym.create(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create(parent: family, name: 'Myrmicinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create(parent: subfamily, name: 'Attini', rank_class: Ranks.lookup(:iczn, :tribe))

      g_strumigenys = Protonym.create(parent: tribe, name: 'Strumigenys', rank_class: Ranks.lookup(:iczn, :genus),
                                      verbatim_author: 'Smith', year_of_publication: 1860, also_create_otu: true)

      TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g_strumigenys, object_taxon_name: g_strumigenys)

      @imported = @import_dataset.import(5000, 100)
    end

    after :all do
      DatabaseCleaner.clean
    end

    let(:results) {@imported}
    let(:g_strumigenys) {Protonym.find_by(name: 'Strumigenys', verbatim_author: 'Smith', year_of_publication: 1860)}

    it 'should import the record' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should create an Otu with the existing genus protonym' do
      expect(Otu.find_by(name: 'sphera_cf1').taxon_name).to eq(g_strumigenys)
    end

    it 'should only use identificaiotn qualifier in name' do
      expect(Otu.where(name: 'sphera_cf1').count).to eq(1)
    end

  end

  context 'when importing an occurrence with a url for institutionCode' do

    before :all do
      @import_dataset = prepare_occurrence_tsv('url_institution_code.tsv', import_settings: { 'restrict_to_existing_nomenclature' => false})

      @repository = Repository.create!(name: 'California Academy of Sciences', acronym: 'CASC',
                                       url: 'http://grbio.org/institution/california-academy-sciences')

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let!(:repository) { @repository }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'the record should have the correct repository' do
      expect(CollectionObject.first.repository).to eq repository
    end

    after :all do
      DatabaseCleaner.clean
    end
  end

  context 'when importing an occurrence with duplicate acronym institutionCode' do
    before :all do
      @import_dataset = prepare_occurrence_tsv('acronym_institution_code.tsv', import_settings: { 'restrict_to_existing_nomenclature' => false,
                                                                                                  'containerize_dup_cat_no' => false})

      @repository = Repository.create!(name: 'Museum of Comparative Zoology, Harvard University, Cambridge, Massachusetts', acronym: 'MCZ')
      @imported = @import_dataset.import(5000, 100)
    end
    after :all do
      DatabaseCleaner.clean
    end

    let(:imported) {@imported}

    it 'should import fine when one institution has the specified acronym' do
      expect(imported.length).to eq(1)
      expect(imported.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should match the correct institution' do
      expect(CollectionObject.first.repository).to eq @repository
    end
  end

  context 'when importing an occurrence with duplicate acronym institutionCode' do
    before :all do
      @import_dataset = prepare_occurrence_tsv('acronym_institution_code.tsv',
                                               import_settings: { 'restrict_to_existing_nomenclature' => false,
                                                                  'containerize_dup_cat_no' => false })

      Repository.create!(name: 'Museum of Comparative Zoology, Harvard University, Cambridge, Massachusetts', acronym: 'MCZ')
      Repository.create!(name: 'Museum of Comparative Zoology', acronym: 'MCZ',
                         url: 'http://grbio.org/institution/museum-comparative-zoology')

      @imported = @import_dataset.import(5000, 100)
    end

    after :all do
      DatabaseCleaner.clean
    end

    let(:imported) {@imported}

    it 'should error when multiple institutions have the same acronym' do
      expect(imported.length).to eq(1)
      expect(imported.map { |row| row.status }).to all(eq('Errored'))
    end

    it 'should report that there were multiple matching acronyms' do
      error_messages = imported.first.metadata['error_data']['messages']['institutionCode']
      expect(error_messages.first).to match(/Could not disambiguate repository name 'MCZ'/)
      expect(error_messages.second).to match(/Multiple repositories with acronym MCZ found/)
      expect(error_messages.third).to match(/No repositories match the name MCZ/)
    end
  end

  context "when importing an occurrence with a type material, but typeStatus taxon doesn't exist" do
    before :all do
      @import_dataset = prepare_occurrence_tsv('type_material/type_material_homonym.tsv',
                                               import_settings: { 'restrict_to_existing_nomenclature' => true,
                                                                  'require_type_material_success' => true })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Formicinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      g_camponotus = Protonym.create!(parent: subfamily, name: 'Camponotus', rank_class: Ranks.lookup(:iczn, :genus))
      g_formica = Protonym.create!(parent: subfamily, name: 'Formica', rank_class: Ranks.lookup(:iczn, :genus))
      g_atta = Protonym.create!(parent: family, name: 'Atta', rank_class: Ranks.lookup(:iczn, :genus))

      g_tanaemyrmex = Protonym.create!(parent: g_camponotus, name: 'Tanaemyrmex', rank_class: Ranks.lookup(:iczn, :subgenus))

      s_fervidus =  Protonym.create!(parent: g_tanaemyrmex, name: 'fervidus', rank_class: Ranks.lookup(:iczn, :species),
                                     verbatim_author: 'Donisthorpe', year_of_publication: 1943, also_create_otu: true)

      s_fervidus.original_genus = g_camponotus
      s_fervidus.original_subgenus = g_tanaemyrmex
      s_fervidus.original_species = s_fervidus

      @imported = @import_dataset.import(5000, 100)
    end

    after :all do
      DatabaseCleaner.clean
    end

    let(:results) {@imported}

    it 'the record should error' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Errored'))
    end

    it 'should report that no names were retured in the wildcard search' do
      error_messages = results.first.metadata['error_data']['messages']['typeStatus']
      expect(error_messages.first).to match(/Could not identify or disambiguate name Formica fervens/)
      expect(error_messages.second).to match(/Could not find exact original combination match for typeStatus/)
      expect(error_messages.third).to match(/No names returned in subgenus wildcard search/)

    end
  end

  context 'when importing an occurrence with identificationQualifier' do
    after(:all) { DatabaseCleaner.clean }

    before :all do
      @import_dataset = prepare_occurrence_tsv('otus/identification_qualifier.tsv', import_settings: { 'restrict_to_existing_nomenclature' => false })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ponerinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Ponerini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Bothroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'the OTU created should reference only identificationQualifier in otu#name' do
      expect(CollectionObject.first.current_otu.name).to eq('sp22a')
    end
  end

  context 'when importing citations via TW:<Model>:source_* columns' do
    after(:all) { DatabaseCleaner.clean }

    before :all do
      @citation_dataset = prepare_occurrence_tsv('citations.tsv', import_settings: { 'restrict_to_existing_nomenclature' => false })

      @source = FactoryBot.create(:valid_source_bibtex, id: 814001)
      @other_source = FactoryBot.create(:valid_source_bibtex, id: 814002, title: 'Other source')

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ponerinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Ponerini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Bothroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      @existing_species = Protonym.create!(parent: genus, name: 'cambouei', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      @citation_dataset.import(50_000, 100)
      @citation_rows = @citation_dataset.core_records.order(:id).to_h do |record|
        [record.get_field_value(:occurrenceID), record.reload]
      end
    end

    def citation_collection_object(row_name)
      CollectionObject.find(@citation_rows.fetch(row_name).metadata.dig('imported_objects', 'collection_object', 'id'))
    end

    def citation_error_keys(row_name)
      @citation_rows.fetch(row_name).metadata.dig('error_data', 'messages').keys
    end

    it 'recognizes citation columns as mapped' do
      %w{TW:Otu:source_id TW:TaxonName:source_is_original TW:CollectionObject:source_pages TW:CollectingEvent:source_id TW:TypeMaterial:source_pages TW:FieldOccurrence:source_id}.each do |field|
        index = @citation_rows['all-models'].send(:get_field_mapping, field)
        expect(@citation_dataset.core_records_mapped_fields).to include(index)
      end
    end

    it 'pre-assesses source_id values once per dataset, shared by its records' do
      dataset = ImportDataset::DarwinCore::Occurrences.find(@citation_dataset.id)
      expect(dataset.citation_source('814001')).to eq(@source)
      expect(dataset.citation_source('999999')).to eq('Source with id 999999 not found')
      expect(dataset.citation_source('abc')).to eq("'abc' is not a valid integer value")
      expect(dataset.core_records.where(status: %w{Imported Errored}).first.import_dataset).to equal(dataset)
    end

    context 'with citations for every supported model' do
      let(:collection_object) { citation_collection_object('all-models') }
      let(:protonym) { collection_object.taxon_determinations.first.otu.taxon_name }

      it 'imports the row' do
        expect(@citation_rows['all-models'].status).to eq('Imported')
      end

      it 'cites the CollectionObject' do
        expect(collection_object.citations.pluck(:source_id, :pages, :is_original)).to eq([[@source.id, '12', nil]])
      end

      it 'cites the CollectingEvent' do
        expect(collection_object.collecting_event.citations.pluck(:source_id, :pages)).to eq([[@source.id, nil]])
      end

      it 'cites the determination Otu' do
        expect(collection_object.taxon_determinations.first.otu.citations.pluck(:source_id, :pages, :is_original)).to eq([[@source.id, '10', false]])
      end

      it 'cites the newly created finest TaxonName as original' do
        expect(protonym.name).to eq('novus')
        expect(protonym.citations.pluck(:source_id, :pages, :is_original)).to eq([[@source.id, '11', true]])
      end

      it 'does not cite ancestors of the finest TaxonName' do
        expect(protonym.parent.citations).to be_empty
      end

      it 'cites the TypeMaterial' do
        type_material = collection_object.type_materials.first
        expect(type_material.citations.pluck(:source_id, :pages)).to eq([[@source.id, '13']])
      end

      it 'adds the Source to the project' do
        expect(ProjectSource.where(source: @source, project_id: Current.project_id)).to exist
      end
    end

    it 'reuses citations on shared existing objects instead of duplicating them' do
      expect(@citation_rows.values_at('shared-1', 'shared-2').map(&:status)).to all(eq('Imported'))
      event = citation_collection_object('shared-1').collecting_event
      expect(citation_collection_object('shared-2').collecting_event).to eq(event)
      expect(event.citations.pluck(:source_id)).to eq([@other_source.id])

      otu = citation_collection_object('shared-1').taxon_determinations.first.otu
      expect(otu.citations.pluck(:source_id, :pages)).to eq([[@other_source.id, '5']])
    end

    it 'cites a FieldOccurrence and ignores CollectionObject citation columns for HumanObservation' do
      record = @citation_rows['observation']
      expect(record.status).to eq('Imported')
      field_occurrence = FieldOccurrence.find(record.metadata.dig('imported_objects', 'field_occurrence', 'id'))
      expect(field_occurrence.citations.pluck(:source_id, :pages)).to eq([[@source.id, '20']])
    end

    it 'ignores FieldOccurrence citation columns for physical specimens' do
      expect(@citation_rows['specimen-ignores-field-occurrence'].status).to eq('Imported')
      expect(citation_collection_object('specimen-ignores-field-occurrence').citations).to be_empty
    end

    it 'errors when citing a TaxonName that already exists' do
      expect(@citation_rows['existing-name'].status).to eq('Errored')
      expect(citation_error_keys('existing-name')).to eq(['TW:TaxonName:source_id'])
      expect(@existing_species.citations).to be_empty
    end

    {
      'missing-source' => 'TW:CollectionObject:source_id',
      'non-integer' => 'TW:Otu:source_id',
      'pages-without-id' => 'TW:Otu:source_pages',
      'bad-is-original' => 'TW:Otu:source_is_original',
      'no-type-material' => 'TW:TypeMaterial:source_id',
      'observation-missing-source' => 'TW:FieldOccurrence:source_id'
    }.each do |row_name, field|
      it "errors #{row_name} rows on #{field} without importing" do
        record = @citation_rows.fetch(row_name)
        expect(record.status).to eq('Errored')
        expect(citation_error_keys(row_name)).to eq([field])
        expect(record.metadata['imported_objects']).to be_nil
      end
    end

    it 'creates no data for errored rows' do
      expect(CollectionObject.count + FieldOccurrence.count).to eq(@citation_rows.values.count { |r| r.status == 'Imported' })
      expect(Citation.where(source_id: 999999)).to be_empty
    end

    it 'marks the opposite occurrence model citation columns ignored' do
      observation = @citation_rows['observation']
      specimen = @citation_rows['specimen-ignores-field-occurrence']
      collection_object_field = observation.send(:get_field_mapping, 'TW:CollectionObject:source_id')
      field_occurrence_field = observation.send(:get_field_mapping, 'TW:FieldOccurrence:source_id')

      expect(observation.ignored_fields).to include(collection_object_field)
      expect(observation.ignored_fields).not_to include(field_occurrence_field)
      expect(specimen.ignored_fields).to include(field_occurrence_field)
      expect(specimen.ignored_fields).not_to include(collection_object_field)
    end
  end

  context 'when importing citations with TW:TaxonDetermination:otu_id' do
    after(:all) { DatabaseCleaner.clean }

    before :all do
      @citation_dataset = prepare_occurrence_tsv('citations_otu_id.tsv')
      @source = FactoryBot.create(:valid_source_bibtex, id: 814001)
      @taxon_name = Protonym.create!(parent_id: 1, name: 'Citationidae', rank_class: Ranks.lookup(:iczn, :family))
      @otu = Otu.create!(id: 814101, taxon_name: @taxon_name)
      @nameless_otu = Otu.create!(id: 814102, name: 'Nameless OTU')

      @citation_dataset.import(50_000, 100)
      @citation_rows = @citation_dataset.core_records.order(:id).to_h do |record|
        [record.get_field_value(:occurrenceID), record]
      end
    end

    def ignored_field_names(record)
      record.ignored_fields.map { |index| record.send(:get_fields_mapping)[index] }
    end

    it 'imports the rows, ignoring TaxonName and TypeMaterial citation columns' do
      expect(@citation_rows.values_at('otu-specimen', 'otu-observation').map(&:status)).to all(eq('Imported'))
      expect(TypeMaterial.count).to eq(0)
      expect(Citation.where(citation_object_type: %w{TaxonName TypeMaterial})).to be_empty
    end

    it 'errors a TaxonName citation when the OTU has no TaxonName' do
      record = @citation_rows['otu-no-name']
      expect(record.status).to eq('Errored')
      expect(record.metadata.dig('error_data', 'messages').keys).to eq(['TW:TaxonName:source_id'])
      expect(ignored_field_names(record)).not_to include('TW:TaxonName:source_id', 'TW:TaxonName:source_pages')
      expect(@nameless_otu.citations).to be_empty
    end

    it 'cites the Otu and the occurrence models' do
      expect(@otu.citations.pluck(:source_id)).to eq([@source.id])
      expect(CollectionObject.first.citations.pluck(:source_id)).to eq([@source.id])
      expect(FieldOccurrence.first.citations.pluck(:source_id, :pages)).to eq([[@source.id, '3']])
    end

    it 'marks TaxonName and TypeMaterial citation columns ignored for a specimen' do
      expect(ignored_field_names(@citation_rows['otu-specimen'])).to include(
        'TW:TaxonName:source_id', 'TW:TaxonName:source_pages', 'TW:TypeMaterial:source_id',
        'TW:FieldOccurrence:source_id', 'TW:FieldOccurrence:source_pages', 'typeStatus'
      )
      expect(ignored_field_names(@citation_rows['otu-specimen'])).not_to include(
        'TW:Otu:source_id', 'TW:CollectionObject:source_id'
      )
    end

    it 'marks TaxonName, TypeMaterial, and CollectionObject citation columns ignored for an observation' do
      expect(ignored_field_names(@citation_rows['otu-observation'])).to include(
        'TW:TaxonName:source_id', 'TW:TaxonName:source_pages', 'TW:TypeMaterial:source_id', 'TW:CollectionObject:source_id'
      )
      expect(ignored_field_names(@citation_rows['otu-observation'])).not_to include(
        'TW:Otu:source_id', 'TW:FieldOccurrence:source_id', 'TW:FieldOccurrence:source_pages'
      )
    end
  end

  context 'when importing an occurrence with scientificNameAuthorship' do

    after(:all) { DatabaseCleaner.clean }

    before :all do
      @import_dataset = prepare_occurrence_tsv('name_with_authorship.tsv', import_settings: { 'restrict_to_existing_nomenclature' => false })

      @person = Person.create!(last_name: 'Forel', first_name: 'Auguste')

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ponerinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Ponerini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Bothroponera', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      @species = Protonym.create!(parent: genus, name: 'cambouei', rank_class: Ranks.lookup(:iczn, :species), year_of_publication: 1891, also_create_otu: true)
      @species.taxon_name_authors << @person

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'the record should have the correct determination' do
      expect(CollectionObject.last.taxon_names).to include @species
    end

    it 'the determination OTU should only reference a taxon name' do
      expect(CollectionObject.last.taxon_determinations.first.otu.name).to eq(nil)
    end
  end

  context 'when importing an occurrence whose type material is a subsequent combination and is missing subgenus' do
    after(:all) { DatabaseCleaner.clean }

    before :all do
      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('type_material/typeStatus_subsequent_combination_without_subgenus.tsv',
                                               import_settings: { 'restrict_to_existing_nomenclature' => true,
                                                                  'require_type_material_success' => true})

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Formicinae', rank_class: Ranks.lookup(:iczn, :subfamily))

      genus = Protonym.create!(parent: subfamily, name: 'Camponotus', rank_class: Ranks.lookup(:iczn, :genus), also_create_otu: true)
      subgenus = Protonym.create!(parent: genus, name: 'Tanaemyrmex', rank_class: Ranks.lookup(:iczn, :subgenus), also_create_otu: true)

      s_atlantis = Protonym.create!(parent: subgenus, name: 'atlantis', rank_class: Ranks.lookup(:iczn, :species),
                                    verbatim_author: 'Forel', year_of_publication: 1890, also_create_otu: true)
      s_maculatus = Protonym.create!(parent: subgenus, name: 'maculatus', rank_class: Ranks.lookup(:iczn, :species),
                                     verbatim_author: '(Fabricius)', year_of_publication: 1782, also_create_otu: true)

      s_hesperius = Protonym.create!(parent: subgenus, name: 'hesperius', rank_class: Ranks.lookup(:iczn, :species),
                                     verbatim_author: 'Emery', year_of_publication: 1893, also_create_otu: true)

      s_hesperius.original_genus = genus
      s_hesperius.original_species = s_maculatus
      s_hesperius.original_subspecies = s_hesperius

      Combination.create!(genus:, subgenus:, species: s_atlantis, subspecies: s_hesperius)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have the correct type material' do
      expect(TypeMaterial.first.protonym).to eq(Protonym.find_by(name: 'hesperius'))
    end
  end
  context 'when importing a subsequent combination with authorship and missing subgenus' do
    after(:all) { DatabaseCleaner.clean }

    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('authorship_missing_subgenus.tsv', import_settings: { 'restrict_to_existing_nomenclature' => true })
      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Formicinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Camponotini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Camponotus', rank_class: Ranks.lookup(:iczn, :genus),
                               verbatim_author: 'Mayr', year_of_publication: 1861)
      genus.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::Gender::Masculine')

      genus_formica = Protonym.create!(parent: subfamily, name: 'Formica', rank_class: Ranks.lookup(:iczn, :genus),
                                       verbatim_author: 'Linnaeus', year_of_publication: 1758)

      subgenus = Protonym.create!(parent: genus, name: 'Tanaemyrmex', rank_class: Ranks.lookup(:iczn, :subgenus),
                                  verbatim_author: 'Ashmead', year_of_publication: 1905)

      @species = Protonym.create!(parent: subgenus, name: 'maculata', rank_class: Ranks.lookup(:iczn, :species),
                                  verbatim_author: '(Fabricius)', year_of_publication: 1782, also_create_otu: true)
      @species.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::PartOfSpeech::Adjective')

      make_original_combination_from_current!(genus)
      make_original_combination_from_current!(genus_formica)
      create_original_combination!(subgenus, { genus: subgenus})
      create_original_combination!(@species, { genus: genus_formica, species: @species})
      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have the correct taxon name in its determinations' do
      expect(CollectionObject.first.taxon_names).to include @species
    end
  end

  context 'when importing an occurrence that is a homonym' do
    after(:all) { DatabaseCleaner.clean }

    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('homonym_name.tsv', import_settings: { 'restrict_to_existing_nomenclature' => true })
      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Myrmicinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Crematogastrini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Carebara', rank_class: Ranks.lookup(:iczn, :genus),
                               verbatim_author: 'Westwood', year_of_publication: 1840)

      g_Oligomyrmex = Protonym.create!(parent: tribe, name: 'Oligomyrmex', rank_class: Ranks.lookup(:iczn, :genus),
                                       verbatim_author: 'Mayr', year_of_publication: 1867)
      g_Oligomyrmex.synonymize_with(genus)

      arnoldi_forel =  Protonym.create!(parent: genus, name: 'arnoldi', rank_class: Ranks.lookup(:iczn, :species),
                                        verbatim_author: '(Forel)', year_of_publication: 1913, also_create_otu: true)
      create_original_combination!(arnoldi_forel, {genus: g_Oligomyrmex, species: arnoldi_forel})

      arnoldi_santschi = Protonym.create!(parent: genus, name: 'arnoldi', rank_class: Ranks.lookup(:iczn, :species),
                                          verbatim_author: '(Santschi)', year_of_publication: 1928, also_create_otu: true)

      g_Pheidologeton = Protonym.create!(parent: tribe, name: 'Pheidologeton', rank_class: Ranks.lookup(:iczn, :genus),
                                         verbatim_author: 'Mayr', year_of_publication: 1862)
      g_Pheidologeton.synonymize_with(genus)
      create_original_combination!(arnoldi_santschi, {genus: g_Pheidologeton, species: arnoldi_santschi})


      # replacement name for arnoldi (Santschi)
      s_kunensis = Protonym.create!(parent: genus, name: 'kunensis', rank_class: Ranks.lookup(:iczn, :species),
                                    verbatim_author: '(Ettershank)', year_of_publication: 1966, also_create_otu: true)
      create_original_combination!(s_kunensis, {genus: g_Pheidologeton, species: s_kunensis})
      set_homonym_replacement_for!(arnoldi_santschi, s_kunensis)


      #### Second name, [Tetraponera insularis Ward, 2022] is unresolved junior homonym of [Tetraponera nigra insularis (Emery, 1901)]
      subfamily = Protonym.create!(parent: family, name: 'Pseudomyrmecinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      genus = Protonym.create!(parent: subfamily, name: 'Tetraponera', rank_class: Ranks.lookup(:iczn, :genus),
                               verbatim_author: 'Smith', year_of_publication: 1852)

      species = Protonym.create!(parent: genus, name: 'insularis', rank_class: Ranks.lookup(:iczn, :species),
                                 verbatim_author: 'Ward', year_of_publication: 2022, also_create_otu: true)
      make_original_combination_from_current!(genus)
      make_original_combination_from_current!(species)

      s_nigra = Protonym.create!(parent: genus, name: 'nigra', rank_class: Ranks.lookup(:iczn, :species),
                                 verbatim_author: '(Jerdon)', year_of_publication: 1851)

      ss_insularis = Protonym.create!(parent: s_nigra, name: 'insularis', rank_class: Ranks.lookup(:iczn, :subspecies),
                                      verbatim_author: 'Emery', year_of_publication: 1901)

      ss_insularis.synonymize_with(s_nigra)
      g_Sima = Protonym.create!(parent: family, name: 'Sima', rank_class: Ranks.lookup(:iczn, :genus),
                                verbatim_author: 'Roger', year_of_publication: 1863)

      create_original_combination!(ss_insularis, {genus: g_Sima, species: s_nigra, subspecies: ss_insularis})

      @imported = @import_dataset.import(5000, 100)
    end


    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(2)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end
  end

  context 'when importing an occurrence with missing subgenus info' do

    after(:all) { DatabaseCleaner.clean }

    #  Formicidae › Formicinae › Camponotini › Camponotus › Camponotus (Tanaemyrmex) › Camponotus kugleri

    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('missing_subgenus.tsv', import_settings: { 'restrict_to_existing_nomenclature' => false })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Formicinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Camponotini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Camponotus', rank_class: Ranks.lookup(:iczn, :genus),
                               verbatim_author: 'Mayr', year_of_publication: 1861)
      genus.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::Gender::Masculine')

      genus_formica = Protonym.create!(parent: subfamily, name: 'Formica', rank_class: Ranks.lookup(:iczn, :genus),
                                       verbatim_author: 'Linnaeus', year_of_publication: 1758)
      genus_formica.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::Gender::Feminine')


      subgenus = Protonym.create!(parent: genus, name: 'Myrmosericus', rank_class: Ranks.lookup(:iczn, :subgenus),
                                  verbatim_author: 'Forel', year_of_publication: 1912)
      species = Protonym.create!(parent: subgenus, name: 'vestita', rank_class: Ranks.lookup(:iczn, :species),
                                 verbatim_author: '(Smith)', year_of_publication: 1858)
      species.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::PartOfSpeech::Adjective')

      @subspecies = Protonym.create!(parent: species, name: 'bombycinus', rank_class: Ranks.lookup(:iczn, :subspecies),
                                     verbatim_author: 'Santschi', year_of_publication: 1930, also_create_otu: true)

      make_original_combination_from_current!(genus)
      make_original_combination_from_current!(subgenus)
      create_original_combination!(species, { genus: genus_formica, species:})
      make_original_combination_from_current!(@subspecies)

      s_cruentatus = Protonym.create!(parent: subgenus, name: 'cruentata', rank_class: Ranks.lookup(:iczn, :species),
                                      verbatim_author: '(Latreille)', year_of_publication: 1802, also_create_otu: true)
      s_cruentatus.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::PartOfSpeech::Adjective')
      create_original_combination!(s_cruentatus, {genus: genus_formica, species: s_cruentatus})

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the 2 records without failing' do
      expect(results.length).to eq(2)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end
  end

  context 'when importing an occurrence that is a homonym with same author' do
    after(:all) { DatabaseCleaner.clean }

    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('homonym_same_author.tsv', import_settings: { 'restrict_to_existing_nomenclature' => true })
      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Pseudomyrmecinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Pseudomyrmecini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Pseudomyrmex', rank_class: Ranks.lookup(:iczn, :genus),
                               verbatim_author: 'Lund', year_of_publication: 1830)
      genus.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::Gender::Masculine')

      g_Pseudomyrma = Protonym.create!(parent: tribe, name: 'Pseudomyrma', rank_class: Ranks.lookup(:iczn, :genus),
                                       verbatim_author: 'Guérin-Méneville', year_of_publication: 1844)
      g_Pseudomyrma.synonymize_with(genus)
      g_Pseudomyrma.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::Gender::Feminine')

      species = Protonym.create!(parent: genus, name: 'unicolor', rank_class: Ranks.lookup(:iczn, :species),
                                 verbatim_author: '(Smith)', year_of_publication: 1855, also_create_otu: true)
      create_original_combination!(species, {genus: g_Pseudomyrma, species:})


      s_mutilloides =  Protonym.create!(parent: genus, name: 'mutilloides', rank_class: Ranks.lookup(:iczn, :species),
                                        verbatim_author: '(Emery)', year_of_publication: 1890, also_create_otu: true)
      create_original_combination!(s_mutilloides, {genus: g_Pseudomyrma, species: s_mutilloides})
      s_mutilloides.synonymize_with(species)

      s_unicolor_1877 = Protonym.create!(parent: genus, name: 'unicolor', rank_class: Ranks.lookup(:iczn, :species),
                                         verbatim_author: '(Smith)', year_of_publication: 1877, also_create_otu: true)
      create_original_combination!(s_unicolor_1877, {genus: g_Pseudomyrma, species: s_unicolor_1877})

      # replacement name for unicolor 1877
      s_monochrous = Protonym.create!(parent: genus, name: 'monochroa', rank_class: Ranks.lookup(:iczn, :species),
                                      verbatim_author: '(Dalla Torre)', year_of_publication: 1892, also_create_otu: true)
      create_original_combination!(s_monochrous, {genus: g_Pseudomyrma, species: s_monochrous})
      set_homonym_replacement_for!(s_unicolor_1877, s_monochrous)

      @imported = @import_dataset.import(5000, 100)
    end


    let!(:results) { @imported }
    let(:errored_data) {results.second.metadata['error_data']['messages']['scientificName']}

    it 'should import the first record without failing, and the second should fail' do
      expect(results.length).to eq(2)
      expect(results.map { |row| row.status }).to eq %w[Imported Errored]
    end

    it 'the second record should report that it found matches, but nothing with author and year' do
      expect(errored_data.first).to include 'Multiple matches found for name unicolor'
      expect(errored_data.second).to include 'No names matched author name'
    end
  end


  context "when importing a taxon whose name has an incorrect spelling, but now matches the current name's conjugation" do
    # Original misspelling is Stigmatomma elongata
    # Correct original spelling is Stigmatomma elongatus
    # Taxon was moved to Fulakora, so name is Fulakora elongata
    # Misspelling name is now Fulakora elongata [sic], which get_protonym will match because it searches `name` before
    # genderized names.

    after(:all) { DatabaseCleaner.clean }
    before(:all) do
      @import_dataset = prepare_occurrence_tsv('conjugation_misspelling.tsv',
                                               import_settings: { 'restrict_to_existing_nomenclature' => true})

      family = Protonym.create!(parent_id: 1, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      genus = Protonym.create!(parent: family, name: 'Fulakora', rank_class: Ranks.lookup(:iczn, :genus))
      TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: genus)

      old_genus = Protonym.create!(parent: family, name: 'Stigmatomma', rank_class: Ranks.lookup(:iczn, :genus))
      TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: old_genus)


      misspelling = Protonym.create!(parent: genus, name: 'elongata', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      correct = Protonym.create!(parent: genus, name: 'elongatum', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)
      TaxonNameClassification::Latinized::PartOfSpeech::Adjective.create!(taxon_name: correct)

      # Create misspelling relationship with correct spelling
      TaxonNameRelationship::Iczn::Invalidating::Usage::IncorrectOriginalSpelling.create!(subject_taxon_name: misspelling, object_taxon_name: correct)

      create_original_combination!(misspelling, {genus: old_genus, species: misspelling})
      create_original_combination!(correct, {genus: old_genus, species: correct})

      @imported = @import_dataset.import(5000, 100)
    end

    let(:results) {@imported}

    it 'should import the 1 row' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have the valid protonym for its determination' do
      expect(CollectionObject.last.taxon_names).to include Protonym.find_by(name: 'elongatum')
    end
  end

  context 'when importing a specimen with authorship information in the type status field' do
    after(:all) { DatabaseCleaner.clean }

    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('type_material/type_material_authorship.tsv', import_settings: {
        'restrict_to_existing_nomenclature' => true,
        'require_type_material_success' => true })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Ponerinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      tribe = Protonym.create!(parent: subfamily, name: 'Ponerini', rank_class: Ranks.lookup(:iczn, :tribe))
      genus = Protonym.create!(parent: tribe, name: 'Bothroponera', rank_class: Ranks.lookup(:iczn, :genus))
      s_cambouei = Protonym.create!(parent: genus, name: 'cambouei', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      make_original_combination_from_current!(s_cambouei)

      g_pachycondyla = Protonym.create!(parent: tribe, name: 'Pachycondyla', rank_class: Ranks.lookup(:iczn, :genus))
      g_euponera = Protonym.create!(parent: tribe, name: 'Euponera', rank_class: Ranks.lookup(:iczn, :genus))
      s_agnivo = Protonym.create!(parent: g_euponera, name: 'agnivo', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      # Create original combination relationship
      create_original_combination!(s_agnivo, {genus: g_pachycondyla, species: s_agnivo})

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    let(:s_cambouei) {Protonym.find_by(name: 'cambouei')}
    let(:s_agnivo) {Protonym.find_by(name: 'agnivo')}

    it 'should import both records without failing' do
      expect(results.length).to eq(2)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'does not create any new protonyms' do
      expect(Protonym.where(name: 'Bothroponera').count).to eq(1)
      expect(Protonym.where(name: 'Euponera').count).to eq(1)
      expect(Protonym.where(name: 'agnivo').count).to eq(1)
      expect(Protonym.where(name: 'cambouei').count).to eq(1)
    end

    it 'should have 2 type material records' do
      expect(TypeMaterial.count).to eq 2
      ids = TypeMaterial.all.pluck(:protonym_id)
      expect(ids).to include(s_cambouei.id)
      expect(ids).to include(s_agnivo.id)
    end
  end

  context 'when importing a specimen with type status homonyms that are also synonyms' do

    # Pseudomyrmex triplaridis boxi (Wheeler, 1942) and
    # Pseudomyrmex triplaridis boxi (Enzmann, 1944) are synonyms of Pseudomyrmex triplaridis.
    #
    # Pseudomyrmex triplaridis boxi (Enzmann, 1944) is an unresolved junior homonym, so the importer cannot use
    # the valid scientificName to distinguish between them (they both would have the scientificName Pseudomyrmex triplaridis)

    after(:all) { DatabaseCleaner.clean }

    before :all do

      init_housekeeping

      @import_dataset = prepare_occurrence_tsv('type_material/type_material_authorship_homonym.tsv', import_settings:
                                               { 'restrict_to_existing_nomenclature' => true,
                                                 'require_type_material_success' => true })

      kingdom = Protonym.create!(parent_id: 1, name: 'Animalia', rank_class: Ranks.lookup(:iczn, :kingdom))
      phylum = Protonym.create!(parent: kingdom, name: 'Arthropoda', rank_class: Ranks.lookup(:iczn, :phylum))
      klass = Protonym.create!(parent: phylum, name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class))
      order = Protonym.create!(parent: klass, name: 'Hymenoptera', rank_class: Ranks.lookup(:iczn, :order))
      family = Protonym.create!(parent: order, name: 'Formicidae', rank_class: Ranks.lookup(:iczn, :family))
      subfamily = Protonym.create!(parent: family, name: 'Pseudomyrmecinae', rank_class: Ranks.lookup(:iczn, :subfamily))
      genus = Protonym.create!(parent: subfamily, name: 'Pseudomyrmex', rank_class: Ranks.lookup(:iczn, :genus))
      s_triplaridis = Protonym.create!(parent: genus, name: 'triplaridis', rank_class: Ranks.lookup(:iczn, :species), also_create_otu: true)

      g_pseudomyrma = Protonym.create!(parent: subfamily, name: 'Pseudomyrma', rank_class: Ranks.lookup(:iczn, :genus))
      create_original_combination!(s_triplaridis, {genus: g_pseudomyrma, specimen: s_triplaridis})


      boxi_wheeler = Protonym.create!(parent: s_triplaridis, name: 'boxi', rank_class: Ranks.lookup(:iczn, :subspecies), also_create_otu: true,
                                      verbatim_author: '(Wheeler)', year_of_publication: 1942)

      boxi_enzmann = Protonym.create!(parent: s_triplaridis, name: 'boxi', rank_class: Ranks.lookup(:iczn, :subspecies), also_create_otu: true,
                                      verbatim_author: '(Enzmann)', year_of_publication: 1944)

      create_original_combination!(boxi_wheeler, {genus: g_pseudomyrma, species: s_triplaridis, subspecies: boxi_wheeler})
      create_original_combination!(boxi_enzmann, {genus: g_pseudomyrma, species: s_triplaridis, subspecies: boxi_enzmann})

      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: boxi_wheeler, object_taxon_name: s_triplaridis)
      TaxonNameRelationship::Iczn::Invalidating::Usage::Synonym.create!(subject_taxon_name: boxi_enzmann, object_taxon_name: s_triplaridis)

      TaxonNameClassification::Iczn::Available::Invalid::Homonym.create!(taxon_name: boxi_enzmann)

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    it 'should have 1 type material record' do
      expect(TypeMaterial.count).to eq 1
      expect(TypeMaterial.first.protonym).to eq(Protonym.find_by(name: 'boxi', year_of_publication: 1942))
    end
  end

  context 'when importing a specimen with an identificationRemark' do
    after(:all) { DatabaseCleaner.clean }

    before :all do
      init_housekeeping

      @import_dataset = prepare_occurrence_tsv(
        'identification_remark.tsv',
        import_settings: { 'restrict_to_existing_nomenclature' => false })

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }

    it 'should import the record without failing' do
      expect(results.length).to eq(1)
      expect(results.map { |row| row.status }).to all(eq('Imported'))
    end

    context 'the TaxonDetermination' do
      let(:d) { CollectionObject.last.current_taxon_determination }

      it 'should have the note' do
        expect(d).to_not be_nil
        expect(d.notes.count).to eq(1)
        expect(d.notes.first.text).to eq('identification note')
      end
    end
  end

  context 'when importing a specimen with a TW:TaxonDetermination:otu_id' do
    after(:all) { DatabaseCleaner.clean }

    before :all do
      init_housekeeping

      @import_dataset = prepare_occurrence_tsv(
        'taxon_determination_otu_id.tsv',
        import_settings: { 'restrict_to_existing_nomenclature' => false })

      Otu.create!(id: 123456, taxon_name: FactoryBot.create(:iczn_species))
      Otu.create!(id: 654321, name: 'No nomenclature OTU')

      @imported = @import_dataset.import(5000, 100)
    end

    let!(:results) { @imported }
    let(:errored_data) {results.select { |r| r.status == 'Errored' }.map { |r| r.metadata.dig('error_data', 'messages') } }

    it 'should leave imported valid records only' do
      tally = results.map(&:status).tally

      expect(tally['Imported']).to eq(4)
      expect(tally['Errored']).to eq(2)
      expect(results.count).to eq(6)
    end

    it 'should associate the correct OTU' do
      expect(Otu.find(123456).taxon_determinations.count).to eq(2)
    end

    it 'should create determination with nomenclature when otu_id is not present' do
      expect(Protonym.joins(otus: :taxon_determinations).where(name: 'andeanus').count).to eq(1)
    end

    it 'should not create type material even when OTU has nomenclature' do
      expect(TypeMaterial.count).to eq(0)
    end

    it 'should not create nomenclature when otu_id is present' do
      expect(Protonym.where(name: 'laevis').count).to eq(0)
    end

    it 'should not import if otu_id is present but not found' do
      expect(errored_data).to include({'TW:TaxonDetermination:otu_id' => ['OTU with id 999999 not found']})
    end
  end
  end


  # @param [Protonym] object_taxon
  def make_original_combination_from_current!(object_taxon)
    ancestors = Protonym.self_and_ancestors_of(object_taxon).index_by { |taxon| taxon.rank&.to_sym }
    create_original_combination!(object_taxon, ancestors)
  end

  # @param [Protonym] object_taxon
  # @param [Hash{Symbol=>Protonym}] ranks
  def create_original_combination!(object_taxon, ranks)
    original_combination_ranks = {
      genus: 'TaxonNameRelationship::OriginalCombination::OriginalGenus',
      subgenus: 'TaxonNameRelationship::OriginalCombination::OriginalSubgenus',
      species: 'TaxonNameRelationship::OriginalCombination::OriginalSpecies',
      subspecies: 'TaxonNameRelationship::OriginalCombination::OriginalSubspecies',
      variety: 'TaxonNameRelationship::OriginalCombination::OriginalVariety',
      form: 'TaxonNameRelationship::OriginalCombination::OriginalForm'
    }.freeze

    ranks.each_pair do |rank, subject|
      rank_class = original_combination_ranks[rank]
      TaxonNameRelationship.create!(type: rank_class, subject_taxon_name: subject, object_taxon_name: object_taxon) if rank_class
    end
  end

  # @param [Protonym] subject The invalid homonym
  # @param [Protonym] replacement The replacement name
  def set_homonym_replacement_for!(subject, replacement)
    TaxonNameRelationship::Iczn::Invalidating::Synonym::Objective::ReplacedHomonym.create!(subject_taxon_name: subject, object_taxon_name: replacement)
  end


  # Set up DatabaseCleaner, stage tsv file for import
  # @param [String] file_name
  # @param [String, nil] description
  # @param [Hash] import_settings
  def prepare_occurrence_tsv(file_name, description = nil, import_settings: {})
    DatabaseCleaner.start

    Current.project_id = 1
    Current.user_id = 1

    ImportDataset::DarwinCore::Occurrences.create!(
      source: fixture_file_upload((Rails.root + 'spec/files/import_datasets/occurrences/' + file_name), 'text/plain'),
      description: description || file_name, # use file name as description if not given
      import_settings:
    ).tap { |i| i.stage }

  end
