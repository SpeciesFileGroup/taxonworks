require 'rails_helper'

describe Utilities::Wikidata, group: :identifiers do
  include WebMock::API

  after { WebMock.reset! }

  let(:api_url) { Utilities::Wikidata::API_URL }

  def stub_wikidata(ids, body)
    stub_request(:get, api_url)
      .with(query: { action: 'wbgetentities', format: 'json', ids: ids, sites: 'enwiki' })
      .to_return(status: 200, body: body.to_json, headers: { 'Content-Type' => 'application/json; charset=utf-8' })
  end

  context '.entities' do
    specify 'returns found entities keyed by id' do
      stub_wikidata('Q42', { entities: { Q42: { type: 'item', id: 'Q42' } } })
      expect(Utilities::Wikidata.entities('Q42')).to eq('Q42' => { 'type' => 'item', 'id' => 'Q42' })
    end

    specify 'requests multiple ids at once, omitting missing ones' do
      stub_wikidata('Q42|Q1', { entities: { Q42: { id: 'Q42' }, Q1: { id: 'Q1', missing: '' } } })
      expect(Utilities::Wikidata.entities(['Q42', 'Q1']).keys).to eq(['Q42'])
    end

    specify 'returns an empty Hash when the API returns an error' do
      stub_wikidata('Q9', { error: { code: 'no-such-entity', info: 'Could not find an entity with the ID "Q9".' } })
      expect(Utilities::Wikidata.entities('Q9')).to eq({})
    end

    specify 'returns an empty Hash for blank ids, without a request' do
      expect(Utilities::Wikidata).not_to receive(:connection)
      expect(Utilities::Wikidata.entities(nil)).to eq({})
      expect(Utilities::Wikidata.entities([' ', ''])).to eq({})
    end

    specify 'raises ArgumentError when more ids than the API permits are requested' do
      ids = (1..(Utilities::Wikidata::MAX_IDS + 1)).map { |i| "Q#{i}" }
      expect { Utilities::Wikidata.entities(ids) }.to raise_error(ArgumentError)
    end

    specify 'raises Faraday::Error when Wikidata is unreachable' do
      stub_request(:get, /www\.wikidata\.org/).to_timeout
      expect { Utilities::Wikidata.entities('Q42') }.to raise_error(Faraday::Error)
    end
  end

  context '.exists?' do
    specify 'is true when the entity is returned' do
      stub_wikidata('Q42', { entities: { Q42: { type: 'item', id: 'Q42' } } })
      expect(Utilities::Wikidata.exists?('Q42')).to be true
    end

    specify 'is false when the entity is flagged missing' do
      stub_wikidata('Q1', { entities: { Q1: { id: 'Q1', missing: '' } } })
      expect(Utilities::Wikidata.exists?('Q1')).to be false
    end

    specify 'is false for blank identifiers' do
      expect(Utilities::Wikidata.exists?('')).to be false
      expect(Utilities::Wikidata.exists?(nil)).to be false
    end

    specify 'matches the recorded cassette' do
      VCR.use_cassette('wikidata-1') do
        expect(Utilities::Wikidata.exists?('Q9999999999999')).to be false
      end
    end
  end
end
