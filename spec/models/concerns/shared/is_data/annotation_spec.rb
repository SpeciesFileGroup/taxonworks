require 'rails_helper'

describe 'Annotation', type: :model do

  let(:test_is_data_annotation_instance) { TestIsDataAnnotation.new }
  let(:test_is_data_annotation_subclass_instance) { TestIsDataAnnotationSubclass.new }

  specify '#move_annotations - only' do
    a = FactoryBot.create(:valid_otu)
    b = FactoryBot.create(:valid_otu)

    FactoryBot.create(:valid_citation, citation_object: a)
    FactoryBot.create(:valid_data_attribute, attribute_subject: a)

    a.move_annotations(to_object: b, only: [:data_attributes])
    expect(b.citations.count).to eq(0)
    expect(b.data_attributes.count).to eq(1)
  end

  specify '#move_annotations except' do
    a = FactoryBot.create(:valid_otu)
    b = FactoryBot.create(:valid_otu)

    c = FactoryBot.create(:valid_citation, citation_object: a)

    a.move_annotations(to_object: b, except: [:citations])

    expect(a.citations.count).to eq(1)
    expect(b.citations.count).to eq(0)
  end

  specify '#move_annotations - citations' do
    a = FactoryBot.create(:valid_otu)
    b = FactoryBot.create(:valid_otu)

    c = FactoryBot.create(:valid_citation, citation_object: a)

    a.move_annotations(to_object: b)

    expect(a.citations.count).to eq(0)
    expect(b.citations.count).to eq(1)
  end

  specify '#clone_annotations - citations' do
    a = FactoryBot.create(:valid_otu)
    b = FactoryBot.create(:valid_otu)

    c = FactoryBot.create(:valid_citation, citation_object: a)

    a.clone_annotations(to_object: b)
    expect(b.citations.count).to eq(1)
  end

  specify '#clone_annotations - except' do
    a = FactoryBot.create(:valid_otu)
    b = FactoryBot.create(:valid_otu)

    c = FactoryBot.create(:valid_citation, citation_object: a)

    a.clone_annotations(to_object: b, except: [:citations])
    expect(b.citations.count).to eq(0)
  end

  specify '#clone_annotations - only' do
    a = FactoryBot.create(:valid_otu)
    b = FactoryBot.create(:valid_otu)

    FactoryBot.create(:valid_citation, citation_object: a)
    FactoryBot.create(:valid_data_attribute, attribute_subject: a)

    a.clone_annotations(to_object: b, only: [:data_attributes])
    expect(b.citations.count).to eq(0)
    expect(b.data_attributes.count).to eq(1)
  end

  ::ANNOTATION_TYPES.each do |t|
    specify "#has_#{t}?" do
      expect(test_is_data_annotation_instance.send("has_#{t}?")).to eq(false)
    end

    specify ".has_#{t}?" do
      expect(TestIsDataAnnotation.send("has_#{t}?")).to eq(false)
    end
  end

  specify '#has_<tags>?' do
    expect(TestIsDataAnnotationSubclass.new.has_tags?).to eq(true)
  end

  specify '.has_<tags>?' do
    expect(TestIsDataAnnotationSubclass.has_tags?).to eq(true)
  end

  specify '#available_annotations_types 1' do
    expect(test_is_data_annotation_instance.available_annotation_types).to contain_exactly()
  end

  specify '#available_annotations_types 2' do
    expect(test_is_data_annotation_subclass_instance.available_annotation_types).to contain_exactly(:tags)
  end

  specify '#available_annotation_types' do
    expect(test_is_data_annotation_instance.available_annotation_types).to contain_exactly()
  end

  specify '#available_annotation_types' do
    expect(test_is_data_annotation_subclass_instance.available_annotation_types).to contain_exactly(:tags)
  end

  specify '#annotation_metadata' do
    expect(test_is_data_annotation_subclass_instance.annotation_metadata).to eq({tags: {total: 0, scope: 'project'}})
  end

  # When a new type fails here, add it to `annotations_hash`
  context '#annotations' do
    ::ANNOTATION_TYPES.each do |t|
      specify "includes #{t}" do
        annotation = FactoryBot.create("valid_#{t.to_s.singularize}")
        annotated = annotation.annotated_object.class.find(annotation.annotated_object.id)

        expect(annotated.annotations[t.to_s.tr('_', ' ')]).to be_a(Enumerable).and be_present
      end
    end

    specify 'is empty without annotations, when attribution is possible' do
      expect(FactoryBot.create(:tiny_random_image).annotations).to eq({})
    end
  end

  context '#annotation_metadata scope' do
    specify 'community data' do
      m = FactoryBot.create(:valid_serial).annotation_metadata
      expect(m[:data_attributes][:scope]).to eq('project')
      expect(m[:alternate_values][:scope]).to eq('community')
      expect(m[:identifiers][:scope]).to eq('mixed')
      expect(m[:notes][:scope]).to eq('project')
    end

    specify 'project data' do
      m = FactoryBot.create(:valid_otu).annotation_metadata
      expect(m.values.map { |v| v[:scope] }.uniq).to eq(['project'])
    end
  end

  context '#annotation_metadata data_attributes on community data' do
    let(:source) { FactoryBot.create(:valid_source_bibtex) }
    let(:other_project) { FactoryBot.create(:valid_project, by: Current.user_id) }

    before do
      FactoryBot.create(:valid_data_attribute, attribute_subject: source)
      FactoryBot.create(:valid_data_attribute, attribute_subject: source, project: other_project)
    end

    specify 'with project_id counts only that project' do
      expect(source.annotation_metadata(Current.project_id)[:data_attributes][:total]).to eq(1)
    end

    specify 'without project_id counts all' do
      expect(source.annotation_metadata[:data_attributes][:total]).to eq(2)
    end
  end
end

class TestIsDataAnnotation < ApplicationRecord
  include FakeTable
  include Shared::IsData::Annotation
end

class TestIsDataAnnotationSubclass < TestIsDataAnnotation
  include Shared::Tags
end
