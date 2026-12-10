require 'rails_helper'

describe Georeferencer, type: :model do
  include ActiveJob::TestHelper

  let(:person) { FactoryBot.create(:valid_person) }
  let(:georeference) { FactoryBot.create(:valid_georeference) }
  let!(:specimen) { Specimen.create!(collecting_event: georeference.collecting_event) }

  specify '#dwc_occurrences' do
    r = Georeferencer.create!(person:, role_object: georeference)
    expect(r.dwc_occurrences).to contain_exactly(specimen.dwc_occurrence)
  end

  specify 'on create triggers dwc rebuild' do
    perform_enqueued_jobs
    expect(specimen.dwc_occurrence.reload.georeferencedBy).not_to eq(person.cached)

    Georeferencer.create!(person:, role_object: georeference)
    perform_enqueued_jobs

    expect(specimen.dwc_occurrence.reload.georeferencedBy).to eq(person.cached)
  end

  specify 'on destroy triggers dwc rebuild' do
    r = Georeferencer.create!(person:, role_object: georeference)
    perform_enqueued_jobs
    expect(specimen.dwc_occurrence.reload.georeferencedBy).to eq(person.cached)

    r.destroy!
    perform_enqueued_jobs

    expect(specimen.dwc_occurrence.reload.georeferencedBy).not_to eq(person.cached)
  end
end
