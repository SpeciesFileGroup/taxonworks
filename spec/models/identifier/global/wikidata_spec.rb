require 'rails_helper'

describe Identifier::Global::Wikidata, type: :model, group: :identifiers do
  include ActiveJob::TestHelper

  let(:id) { Identifier::Global::Wikidata.new(identifier_object: FactoryBot.create(:valid_person)) }

  specify 'dwc_occurrence hooks - Collector' do
    s = Specimen.create(collecting_event: FactoryBot.create(:valid_collecting_event))
    p = FactoryBot.build(:valid_person)
    s.collecting_event.collectors << p

    Identifier::Global::Wikidata.create!(identifier_object: p, identifier: 'Q123' )

    perform_enqueued_jobs

    expect(s.dwc_occurrence.reload.recordedByID).to eq('Q123')
  end

  specify 'dwc_occurrence hooks - Determiner' do
    s = Specimen.create!
    p = FactoryBot.build(:valid_person)
    t = FactoryBot.build(:valid_taxon_determination, determiners: [p], taxon_determination_object: s)

    Identifier::Global::Wikidata.create!(identifier_object: p, identifier: 'Q123' )

    perform_enqueued_jobs

    expect(s.dwc_occurrence.reload.identifiedByID).to eq('Q123')
  end

  context 'looking for data', vcr: true do
    specify 'matches "namespace" 1' do
      id.identifier = 'Q9999999999999' # hmmm

      VCR.use_cassette('wikidata-1') do
        id.valid?
      end
      expect(id.errors.messages[:identifier]).to include("Can not find #{id.identifier} in wikidata.")
    end
  end

  specify 'is invalid, with a distinct message, when Wikidata is unreachable' do
    allow(Utilities::Wikidata).to receive(:exists?).and_raise(Faraday::ConnectionFailed.new('execution expired'))
    id.identifier = 'Q123'
    id.valid?
    expect(id.errors.messages[:identifier]).to include('Q123 could not be verified, Wikidata is unreachable. Try again later.')
  end

  specify 'does not cache a failed lookup' do
    allow(Utilities::Wikidata).to receive(:exists?).and_raise(Faraday::ConnectionFailed.new('execution expired'))
    id.identifier = 'Q123'
    id.valid?
    allow(Utilities::Wikidata).to receive(:exists?).and_return(true)
    expect(id.valid?).to be true
  end

  specify 'matches "namespace" 1' do
    id.identifier = '--123'
    id.valid?
    expect(id.errors.messages[:identifier]).to_not be_empty
  end

  specify 'matches "namespace" 2' do
    id.identifier = 'Q123'
    id.valid?
    expect(id.errors.messages[:identifier]).to be_empty
  end

  specify 'matches "namespace" 3' do
    id.identifier = 'P123'
    id.valid?
    expect(id.errors.messages[:identifier]).to be_empty
  end

  specify 'matches "namespace" 3' do
    id.identifier = 'PR123'
    id.valid?
    expect(id.errors.messages[:identifier]).to_not be_empty
  end

  specify '#namespace_string' do
    id.identifier = 'P123'
    expect(id.namespace_string).to eq('P')
  end

  specify '#uri 1' do
    id.identifier = 'P123'
    expect(id.uri).to eq('http://www.wikidata.org/wiki/Property:P123')
  end

  specify '#uri 2' do
    id.identifier = 'Q123'
    expect(id.uri).to eq('http://www.wikidata.org/wiki/Q123')
  end

end
