require 'rails_helper'

describe Queries::Concerns::Identifiers, type: :model, group: [:identifiers, :filter] do

  let(:query) { Queries::CollectionObject::Filter.new({}) }
  let!(:n1) { Namespace.create!(name: 'First', short_name: 'second')}
  let!(:n2) { Namespace.create!(name: 'Third', short_name: 'fourth')}

  let!(:co1) { Specimen.create! }
  let!(:co2) { Lot.create!(total: 2) }

  let!(:i1) { Identifier::Local::CatalogNumber.create!(namespace: n1, identifier: '123', identifier_object: co1) }
  let!(:i2) { Identifier::Local::CatalogNumber.create!(namespace: n2, identifier: '453', identifier_object: co2) }

  specify '#local_identifiers_container_match' do
    c = FactoryBot.create(:valid_container)
    e = FactoryBot.create(:valid_specimen, contained_in: c)
    e.identifiers << FactoryBot.create(:valid_identifier_local)

    query.local_identifiers = false
    expect(query.local_identifiers_container_match).to eq(nil)
  end

  specify '#local_identifiers false 2' do
    c = FactoryBot.create(:valid_container)
    e = FactoryBot.create(:valid_specimen, contained_in: c)
    e.identifiers << FactoryBot.create(:valid_identifier_local)

    query.local_identifiers = false
    expect(query.all).to contain_exactly()
  end

  specify '#local_identifiers false' do
    c = FactoryBot.create(:valid_container)
    e = FactoryBot.create(:valid_specimen, contained_in: c)  # not this
    n = FactoryBot.create(:valid_specimen)

    c.identifiers << FactoryBot.create(:valid_identifier_local)
    n.identifiers << FactoryBot.create(:valid_identifier_local) # or this

    s = Specimen.create!

    query.local_identifiers = false
    expect(query.all).to contain_exactly(s)
  end

  specify '#local_identifiers true' do
    c = FactoryBot.create(:valid_container)
    e = FactoryBot.create(:valid_specimen, contained_in: c)
    n = FactoryBot.create(:valid_specimen)

    c.identifiers << FactoryBot.create(:valid_identifier_local) # on container
    n.identifiers << FactoryBot.create(:valid_identifier_local) # on specimen

    query.local_identifiers = true
    expect(query.all).to contain_exactly(e, n, co1, co2)
  end

  specify '#match_identifiers_delimiter' do
    expect(query.match_identifiers_delimiter).to eq(',')
  end

  specify '#match_identifiers' do
    query.match_identifiers = "a,b,   c, #{co1.id}, 99"
    query.match_identifiers_type = 'internal'
    expect(query.identifiers_to_match).to contain_exactly(co1.to_param, '99')
  end

  specify '#match_identifiers 1' do
    query.match_identifiers = "a,b,   c, #{co1.id}, 99"
    query.match_identifiers_type = 'internal'
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify '#match_identifiers 2' do
    query.match_identifiers = "a,b,  #{n1.short_name} 123 \n\n,  c, #{co1.id}, 99"
    query.match_identifiers_type = 'identifier'
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify '#match_identifiers 2 #match_identifiers_caseless' do
    i1.update!(identifier: 'A123') # mixed case on both sides
    query.match_identifiers = "a,b,  #{i1.cached.swapcase} \n\n,  c, #{co1.id}, 99"
    query.match_identifiers_type = 'identifier'
    query.match_identifiers_caseless = true
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify '#match_identifiers 2 #match_identifiers_caseless false' do
    query.match_identifiers = "#{n1.short_name.swapcase} 123, #{n2.short_name} 453"
    query.match_identifiers_type = 'identifier'
    query.match_identifiers_caseless = false
    expect(query.all.pluck(:id)).to contain_exactly(co2.id)
  end

  specify '#match_identifiers_delimiter blank falls back to the default' do
    query.match_identifiers = "#{i1.cached}"
    query.match_identifiers_delimiter = ''
    query.match_identifiers_type = 'identifier'
    query.match_identifiers_partial = true
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify 'order_by :match_identifiers without a match_identifiers_type does not narrow results' do
    query.match_identifiers = i1.cached
    query.order_by = :match_identifiers
    expect(query.all.pluck(:id)).to contain_exactly(co1.id, co2.id)
  end

  specify 'order_by :match_identifiers keeps identifiers outside any project' do
    person = FactoryBot.create(:valid_person)
    orcid = FactoryBot.create(:identifier_global_orcid, identifier_object: person, identifier: 'http://orcid.org/0000-0002-1825-0097')
    expect(orcid.reload.project_id).to be_nil

    q = Queries::Person::Filter.new({})
    q.match_identifiers = orcid.cached
    q.match_identifiers_type = 'identifier'
    q.order_by = :match_identifiers
    expect(q.all.pluck(:id)).to eq([person.id])
  end

  context "match_identifiers_type 'dwc_occurrence_id'" do
    let!(:uuid) { SecureRandom.uuid }

    before do
      Identifier::Global::Uuid::TaxonworksDwcOccurrence.create!(identifier: uuid, identifier_object: co1)
      query.match_identifiers_type = 'dwc_occurrence_id'
    end

    specify 'matches the occurrence UUID' do
      query.match_identifiers = "#{uuid}, 99"
      expect(query.all.pluck(:id)).to contain_exactly(co1.id)
    end

    specify 'does not match other identifier types' do
      query.match_identifiers = "#{n2.short_name} 453"
      expect(query.all.pluck(:id)).to contain_exactly()
    end
  end

  context '#match_identifiers_partial' do
    before { query.match_identifiers_type = 'identifier' }

    specify 'exact by default, substrings do not match' do
      query.match_identifiers = '12'
      expect(query.all).to contain_exactly()
    end

    specify 'matches substrings of cached' do
      query.match_identifiers = "123\n453"
      query.match_identifiers_delimiter = '\n'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly(co1, co2)
    end

    specify 'is caseless by default' do
      query.match_identifiers = 'SECOND 12'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly(co1)
    end

    specify 'respects match_identifiers_caseless false' do
      query.match_identifiers = 'SECOND 12'
      query.match_identifiers_partial = true
      query.match_identifiers_caseless = false
      expect(query.all).to contain_exactly()
    end

    specify 'non-numeric internal ids match nothing' do
      query.match_identifiers = 'abc'
      query.match_identifiers_type = 'internal'
      expect(query.all).to contain_exactly()
    end

    specify 'is ignored for internal ids' do
      query.match_identifiers = co1.id.to_s
      query.match_identifiers_type = 'internal'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly(co1)
    end

    specify 'ignores blank entries' do
      query.match_identifiers = "second 12\n\n   \nsecond 99"
      query.match_identifiers_delimiter = '\n'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly(co1)
    end

    specify 'ignores values without 3 letters or digits in a row, or 2 next to a separator' do
      # '45', 'h 4' and 'h 4 5' would match co2's 'fourth 453'
      query.match_identifiers = "45\nh 4\nh 4 5\n%\nsecond 12"
      query.match_identifiers_delimiter = '\n'
      query.match_identifiers_partial = true
      expect(query.identifiers_to_match).to eq(['second 12'])
      expect(query.all).to contain_exactly(co1)
    end

    specify 'matches 2 letters or digits next to a separator' do
      query.match_identifiers = "h 45\nd 12"
      query.match_identifiers_delimiter = '\n'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly(co1, co2)
    end

    specify 'matches nothing when every value is ignored' do
      query.match_identifiers = "45\nh 4"
      query.match_identifiers_delimiter = '\n'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly()
    end

    specify 'a list of only blank entries does not restrict' do
      # Not blank itself, only its entries are
      query.match_identifiers = ' , ,  '
      query.match_identifiers_partial = true
      expect(query.match_identifiers_facet).to be_nil
      expect(query.all).to contain_exactly(co1, co2)
    end

    specify 'does not ignore short values when exact' do
      query.match_identifiers = "45\nsecond 123"
      query.match_identifiers_delimiter = '\n'
      expect(query.identifiers_to_match).to eq(['45', 'second 123'])
    end

    specify 'matches LIKE wildcard characters literally' do
      query.match_identifiers = 'second 1_3'
      query.match_identifiers_partial = true
      expect(query.all).to contain_exactly()
    end

    context 'with UUIDs' do
      # Contains '453', as co2's catalog number does
      let!(:uuid) { '45300000-0000-4000-8000-000000000000' }

      before do
        Identifier::Global::Uuid::TaxonworksDwcOccurrence.create!(identifier: uuid, identifier_object: co1)
      end

      specify 'does not match part of a UUID' do
        query.match_identifiers = uuid[0..12]
        query.match_identifiers_partial = true
        expect(query.all).to contain_exactly()
      end

      specify 'still matches a whole UUID exactly' do
        query.match_identifiers = uuid
        expect(query.all).to contain_exactly(co1)
      end

      specify 'sort as listed ignores UUIDs' do
        # co1's UUID also contains '453', but co1 sorts at 'second 1'
        query.match_identifiers = "453\nsecond 1"
        query.match_identifiers_delimiter = '\n'
        query.match_identifiers_partial = true
        query.order_by = :match_identifiers
        expect(query.all.to_a).to eq([co2, co1])
      end
    end

    specify 'is ignored for dwc_occurrence_id' do
      query.match_identifiers = 'abc'
      query.match_identifiers_type = 'dwc_occurrence_id'
      query.match_identifiers_partial = true
      expect(query.match_identifiers_patterns).to eq(['abc'])
    end
  end

  specify '#identifiers' do
    s = FactoryBot.create(:valid_specimen)
    d = FactoryBot.create(:valid_identifier, identifier_object: s)
    query.identifiers = false
    expect(query.all.pluck(:id)).to contain_exactly()
  end

  specify '#identifiers 1' do
    t =  FactoryBot.create(:valid_specimen)

    Identifier.destroy_all # purge random dwc_occurrence based identifiers that might match
    s = FactoryBot.create(:valid_specimen)
    d = FactoryBot.create(:valid_identifier, identifier_object: s)
    query.identifiers = true
    expect(query.all.pluck(:id)).to contain_exactly(s.id)
  end

  specify '#namespace_id' do
    query.namespace_id = n1.id
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify 'range 1' do
    query.identifier_start = '123'
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify 'range 2' do
    query.identifier_start = '120'
    query.identifier_end = '200'
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end

  specify 'range 3' do
    query.identifier_start = '120'
    query.identifier_end = '453'
    expect(query.all.pluck(:id)).to contain_exactly(co1.id, co2.id)
  end

  specify 'range 4' do
    query.namespace_id = n2.id
    query.identifier_start = '120'
    query.identifier_end = '457'
    expect(query.all.pluck(:id)).to contain_exactly(co2.id)
  end

  specify 'range 5' do
    query.namespace_id = 999
    query.identifier_start = '120'
    query.identifier_end = '457'
    expect(query.all.pluck(:id)).to contain_exactly()
  end

  specify 'range 6 virtual namespace' do
    co3 = Specimen.create!
    n3 = Namespace.create!(name: 'Fifth', short_name: 'sixth', is_virtual: true)
    Identifier::Local::CatalogNumber.create!(namespace: n3, identifier: 'superZekret234', identifier_object: co3)
    query.identifier_start = '200'
    query.identifier_end = '457'
    expect(query.all.pluck(:id)).to contain_exactly(co2.id, co3.id)
  end

  specify '#identifier_exact 1' do
    query.identifier_exact = true
    query.identifier = i2.cached
    expect(query.all.pluck(:id)).to contain_exactly(co2.id)
  end

  specify '#identifier_exact 2' do
    Identifier::Global.destroy_all # purge random dwc_occurrence based identifiers that might match
    query.identifier_exact = false
    query.identifier = '1'
    expect(query.all.pluck(:id)).to contain_exactly(co1.id)
  end
end
