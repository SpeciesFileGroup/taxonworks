require 'rails_helper'

describe Shared::DwcRoleAgent, type: :model, group: :darwin_core do
  include ActiveJob::TestHelper

  let(:person) { FactoryBot.create(:valid_person) }
  let(:other_project) { FactoryBot.create(:valid_project) }

  # For each DwcOccurrence `person_id` role param, gives `person` that role on
  # a collection object and a field occurrence in Current.project_id.
  let(:role_builders) {
    {
      determiner_id: lambda {
        s = Specimen.create!
        Determiner.create!(
          person:,
          role_object: FactoryBot.create(:valid_taxon_determination, taxon_determination_object: s)
        )
        f = FactoryBot.create(:valid_field_occurrence)
        Determiner.create!(person:, role_object: f.taxon_determinations.first)
      },
      georeferencer_id: lambda {
        g = FactoryBot.create(:valid_georeference)
        Georeferencer.create!(person:, role_object: g)
        Specimen.create!(collecting_event: g.collecting_event)
        FactoryBot.create(:valid_field_occurrence, collecting_event: g.collecting_event)
      },
      collector_id: lambda {
        ce = FactoryBot.create(:valid_collecting_event)
        Collector.create!(person:, role_object: ce)
        Specimen.create!(collecting_event: ce)
        FactoryBot.create(:valid_field_occurrence, collecting_event: ce)
      }
    }
  }

  def in_project(project_id)
    original_project_id = Current.project_id
    Current.project_id = project_id
    yield
  ensure
    Current.project_id = original_project_id
  end

  specify 'the spec builds every DwcOccurrence person_id role' do
    expect(role_builders.keys)
      .to match_array(Queries::DwcOccurrence::Filter::PERSON_ROLE_PARAMS)
  end

  specify 'every role class that refreshes DwcOccurrences is a DwcOccurrence person_id role' do
    Rails.application.eager_load! # so that `descendants` is complete
    refreshing_roles = Role.descendants.select { |r| r.include?(Shared::DwcOccurrenceHooks) }

    expect(refreshing_roles.map { |r| :"#{r.name.underscore}_id" })
      .to match_array(Queries::DwcOccurrence::Filter::PERSON_ROLE_PARAMS)
  end

  specify '.occurrences_for matches the DwcOccurrence person_id facet, across projects' do
    project_ids = [Current.project_id, other_project.id]

    project_ids.each do |project_id|
      in_project(project_id) { role_builders.each_value(&:call) }
    end

    perform_enqueued_jobs

    expected = project_ids.flat_map do |project_id|
      in_project(project_id) do
        ids = Queries::DwcOccurrence::Filter.new(person_id: [person.id]).all.pluck(:id)
        # One collection object and one field occurrence per role
        expect(ids.size).to eq(2 * role_builders.size)
        ids
      end
    end

    expect(Shared::DwcRoleAgent.occurrences_for(person).pluck(:id))
      .to contain_exactly(*expected)
  end
end
