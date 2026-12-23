require 'rails_helper'

describe InternalAttribute, type: :model do
  include ActiveJob::TestHelper

  let(:internal_attribute) { InternalAttribute.new }
  let(:otu) { FactoryBot.build(:valid_otu) }
  let(:predicate) { FactoryBot.create(:valid_controlled_vocabulary_term_predicate) }

  specify 'dwc_occurrences' do
    c = FactoryBot.create(:valid_collecting_event)
    s = Specimen.create!(collecting_event: c)

    expect(s.dwc_occurrence.waterBody).to eq(nil)

    p = FactoryBot.create(:valid_predicate, uri: 'http://rs.tdwg.org/dwc/terms/waterBody')
    d = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: c, predicate: p) 

    perform_enqueued_jobs

    expect(s.dwc_occurrence.reload.waterBody).to eq(d.value)

    d.update!(value: 'foo')

    perform_enqueued_jobs

    expect(s.dwc_occurrence.reload.waterBody).to eq('foo')
  end

  context '#dwc_occurrences on a georeference' do
    let(:georeference) { FactoryBot.create(:valid_georeference) }
    let!(:specimen) { Specimen.create!(collecting_event: georeference.collecting_event) }
    let(:georeferenced_by) { FactoryBot.create(:valid_predicate, uri: 'http://rs.tdwg.org/dwc/terms/georeferencedBy') }

    specify 'georeferencedBy, no georeferencers' do
      d = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: georeference, predicate: georeferenced_by)
      expect(d.dwc_occurrences).to contain_exactly(specimen.dwc_occurrence)
    end

    specify 'georeferencedBy by predicate name' do
      p = FactoryBot.create(:valid_predicate, name: 'georeferencedBy')
      d = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: georeference, predicate: p)
      expect(d.dwc_occurrences).to contain_exactly(specimen.dwc_occurrence)
    end

    specify 'georeferencedBy, with georeferencers' do
      Georeferencer.create!(person: FactoryBot.create(:valid_person), role_object: georeference)
      d = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: georeference, predicate: georeferenced_by)
      expect(d.dwc_occurrences).to be_empty
    end

    specify 'other predicates' do
      d = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: georeference, predicate:)
      expect(d.dwc_occurrences).to be_empty
    end
  end

  specify '.add_value' do
    a = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu, value: '22')
    b = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu, value: '99')

    o = FactoryBot.create(:valid_otu) # add one for this

    q = Queries::Otu::Filter.new({}) # all

    InternalAttribute.add_value(q, a.predicate.id, '22')

    expect(InternalAttribute.count).to eq(3)
    expect(InternalAttribute.order(:id).last.attribute_subject).to eq(o)
    expect(InternalAttribute.order(:id).last.value).to eq('22')
  end

  specify '.update_value' do
    a = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu)
    b = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu)

    q = Queries::Otu::Filter.new( otu_id: otu.id)

    InternalAttribute.update_value(q, a.predicate.id, a.value, '22')

    a.reload

    expect([a.value, b.value]).to eq(['22', b.value])
  end

  context '.batch_update_or_create on a filter not supported as a DataAttribute subquery' do
    let(:source_in_scope) { FactoryBot.create(:valid_source_bibtex) }
    let(:source_out_of_scope) { FactoryBot.create(:valid_source_bibtex) }
    let(:otu_out_of_scope) { FactoryBot.create(:valid_otu) }

    let!(:in_scope) { InternalAttribute.create!(predicate:, value: 'A', attribute_subject: source_in_scope) }
    let!(:out_of_scope_source) { InternalAttribute.create!(predicate:, value: 'A', attribute_subject: source_out_of_scope) }
    let!(:out_of_scope_otu) { InternalAttribute.create!(predicate:, value: 'A', attribute_subject: otu_out_of_scope) }

    def batch_update(value_from)
      InternalAttribute.batch_update_or_create(
        ActionController::Parameters.new(
          source_query: { source_id: [source_in_scope.id] },
          predicate_id: predicate.id,
          value_from:,
          value_to: 'B'
        )
      )
    end

    specify 'with value_from updates only attributes on filtered records' do
      batch_update('A')
      expect([in_scope, out_of_scope_source, out_of_scope_otu].map { |a| a.reload.value }).to eq(%w{B A A})
    end

    specify 'with blank value_from updates only attributes on filtered records' do
      batch_update('')
      expect([in_scope, out_of_scope_source, out_of_scope_otu].map { |a| a.reload.value }).to eq(%w{B A A})
    end

    specify 'with value_from leaves other values on filtered records alone' do
      other_value = InternalAttribute.create!(predicate:, value: 'C', attribute_subject: source_in_scope)
      batch_update('A')
      expect([in_scope, other_value].map { |a| a.reload.value }).to eq(%w{B C})
    end
  end

  specify '.batch_update_or_create on an Otu filter does not update other subject types' do
    # Same id on both subjects, so only attribute_subject_type tells them apart.
    shared_id = 987654321
    o = FactoryBot.create(:valid_otu, id: shared_id)
    a = InternalAttribute.create!(predicate:, value: 'A', attribute_subject: o)
    b = InternalAttribute.create!(predicate:, value: 'A', attribute_subject: FactoryBot.create(:valid_collection_object, id: shared_id))

    InternalAttribute.batch_update_or_create(
      ActionController::Parameters.new(
        otu_query: { otu_id: [o.id] },
        predicate_id: predicate.id,
        value_from: '',
        value_to: 'B'
      )
    )

    expect([a.reload.value, b.reload.value]).to eq(%w{B A})
  end

  specify '.batch_update_or_create raises on more than one top-level query' do
    expect {
      InternalAttribute.batch_update_or_create(
        ActionController::Parameters.new(
          otu_query: { otu_id: [otu.id] },
          collection_object_query: { collection_object_id: [1] },
          predicate_id: predicate.id,
          value_from: '',
          value_to: 'B'
        )
      )
    }.to raise_error(TaxonWorks::Error::NestedQuery)
  end

  specify '.batch_create 1' do
    o1 = FactoryBot.create(:valid_otu)
    o2 = FactoryBot.create(:valid_otu)

    p = FactoryBot.create(:valid_predicate)

    h = {
      attribute_subject_id: [o1.id, o2.id],
      attribute_subject_type: 'Otu',
      controlled_vocabulary_term_id: p.id,
      value: 22
    }

    p = ActionController::Parameters.new(h)
    p.permit!

    InternalAttribute.batch_create(p)

    expect(InternalAttribute.count).to eq(2)
    expect(InternalAttribute.first.value).to eq('22')
  end

  specify '.batch_update_or_create 1' do
    a = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu)
    b = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu)

    q = Queries::Otu::Filter.new( otu_id: otu.id)

    h = {
      otu_query: q.params,
      predicate_id: b.predicate.id,
      value_from: b.value,
      value_to: '22'
    }

    p = ActionController::Parameters.new(h)

    InternalAttribute.batch_update_or_create(p)

    expect(InternalAttribute.count).to eq(2)
    expect(InternalAttribute.order(:id).map(&:value)).to eq([a.value, '22'])

    expect(InternalAttribute.order(:id).map(&:controlled_vocabulary_term_id)).to eq(
      [ a.controlled_vocabulary_term_id,
        b.controlled_vocabulary_term_id,
      ])
  end

  specify '.batch_update_or_create 2' do
    p1 = FactoryBot.create(:valid_controlled_vocabulary_term_predicate)

    a = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu)
    b = FactoryBot.create(:valid_data_attribute_internal_attribute, attribute_subject: otu)

    q = Queries::Otu::Filter.new( otu_id: otu.id)

    h = {
      otu_query: q.params,
      predicate_id: p1.id,
      value_from: a.value,
      value_to: '22'
    }

    p = ActionController::Parameters.new(h)

    InternalAttribute.batch_update_or_create(p)

    expect(InternalAttribute.count).to eq(3)
    expect(InternalAttribute.order(:id).map(&:value)).to eq([a.value, b.value, '22'])
  end


  context 'validation' do
    before(:each) {
      internal_attribute.valid?
    }
    context 'requires' do
      specify 'predicate' do
        expect(internal_attribute.errors.include?(:predicate)).to be_truthy
      end
    end

    context 'uniqueness' do
      let!(:da1) { InternalAttribute.create!(predicate: predicate, value: '1234', attribute_subject: otu) }

      specify 'same predicate, same value, is not allowed' do
        expect( InternalAttribute.new(predicate: predicate, value: '1234', attribute_subject: otu).valid?).to be_falsey
      end

      specify 'same predicate, different values are allowed' do
        expect( InternalAttribute.create!(predicate: predicate, value: '4567', attribute_subject: otu)).to be_truthy
      end

      specify 'different predicate, same value are allowed' do
        expect( InternalAttribute.create!(predicate: FactoryBot.create(:valid_predicate), value: '1234', attribute_subject: otu)).to be_truthy
      end
    end
  end

  specify 'a valid record can be created' do
    expect(InternalAttribute.create(predicate: predicate, value: '1234', attribute_subject: otu)).to be_truthy
  end

  specify 'non-persisted data attribute with non-persisted predicate' do
    internal_attribute.value = '1234'
    otu
    internal_attribute.attribute_subject = otu
    new_predicate = FactoryBot.build(:valid_predicate)
    internal_attribute.predicate = new_predicate

    [new_predicate, internal_attribute].each {|o| o.save!}
  end

  specify '#predicate returns' do
    i =  InternalAttribute.create(predicate: predicate, value: '1234', attribute_subject: otu)
    expect(i.predicate).to eq(predicate)
    i.reload
    expect(i.predicate).to eq(predicate)
  end

  specify 'a valid record can be created with reference to superclass' do
    i = DataAttribute.create(
      controlled_vocabulary_term_id:  predicate.id,
      type: 'InternalAttribute',
      value: '1234', attribute_subject: otu)
    expect(i.valid?).to be(true)

  end

  specify 'a valid record can be created with reference to superclass' do
    i = DataAttribute.create!(
      controlled_vocabulary_term_id:  predicate.id,
      type: 'InternalAttribute',
      value: '1234', attribute_subject: otu
    )
    expect(i.valid?).to be(true)

    o = DataAttribute.find(i.id)
    expect(o.predicate).to eq(i.predicate)
    expect(o.predicate).to eq(predicate)
  end
end

