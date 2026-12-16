require 'rails_helper'

describe BiologicalAssociationsHelper, type: :helper do

  context '#extended_hash' do
    let(:biological_relationship) {
      FactoryBot.create(:valid_biological_relationship)
    }
    let(:taxon_name) { FactoryBot.create(:valid_protonym) }
    let(:otu) { FactoryBot.create(:valid_otu, taxon_name:) }
    let(:otu_without_name) { FactoryBot.create(:valid_otu) }
    let(:specimen) { FactoryBot.create(:valid_specimen) }

    def extended_row(biological_association)
      helper.extended_hash(
        BiologicalAssociation.where(id: biological_association.id)
      ).first
    end

    specify 'Otu subject, Otu object' do
      ba = BiologicalAssociation.create!(
        biological_relationship:,
        biological_association_subject: otu,
        biological_association_object: otu_without_name
      )

      r = extended_row(ba)
      expect(r[:subject_otu_id]).to eq(otu.id)
      expect(r[:subject_taxon_name_id]).to eq(taxon_name.id)
      expect(r[:object_otu_id]).to eq(otu_without_name.id)
      expect(r[:object_taxon_name_id]).to be_nil
    end

    specify 'determined CollectionObject subject uses its current OTU' do
      older_otu = FactoryBot.create(:valid_otu)
      # New determinations are added at the top (position 1)
      TaxonDetermination.create!(
        taxon_determination_object: specimen, otu: older_otu
      )
      TaxonDetermination.create!(
        taxon_determination_object: specimen, otu:
      )

      ba = BiologicalAssociation.create!(
        biological_relationship:,
        biological_association_subject: specimen,
        biological_association_object: otu_without_name
      )

      r = extended_row(ba)
      expect(r[:subject_type]).to eq('CollectionObject')
      expect(r[:subject_otu_id]).to eq(otu.id)
      expect(r[:subject_taxon_name_id]).to eq(taxon_name.id)
    end

    specify 'undetermined CollectionObject object has nil OTU and name' do
      ba = BiologicalAssociation.create!(
        biological_relationship:,
        biological_association_subject: otu,
        biological_association_object: specimen
      )

      r = extended_row(ba)
      expect(r[:object_otu_id]).to be_nil
      expect(r[:object_taxon_name_id]).to be_nil
    end

    specify 'FieldOccurrence subject uses its current OTU' do
      field_occurrence = FactoryBot.create(:valid_field_occurrence)
      field_occurrence.taxon_determinations.first.update!(otu:)

      ba = BiologicalAssociation.create!(
        biological_relationship:,
        biological_association_subject: field_occurrence,
        biological_association_object: otu_without_name
      )

      r = extended_row(ba)
      expect(r[:subject_otu_id]).to eq(otu.id)
      expect(r[:subject_taxon_name_id]).to eq(taxon_name.id)
    end

    specify 'AnatomicalPart object uses its cached origin OTU' do
      anatomical_part = FactoryBot.create(
        :valid_anatomical_part, taxon_determination_otu: otu
      )

      ba = BiologicalAssociation.create!(
        biological_relationship:,
        biological_association_subject: otu_without_name,
        biological_association_object: anatomical_part
      )

      r = extended_row(ba)
      expect(r[:object_otu_id]).to eq(otu.id)
      expect(r[:object_taxon_name_id]).to eq(taxon_name.id)
    end
  end

  context '#simple_hash' do
    let(:biological_relationship) {
      FactoryBot.create(:valid_biological_relationship)
    }
    let(:otu) { FactoryBot.create(:valid_otu) }
    let(:other_otu) { FactoryBot.create(:valid_otu) }

    specify 'reads labels, relationship and properties from the index' do
      %w{adult female}.each do |name|
        FactoryBot.create(
          :valid_biological_relationship_subject_type,
          biological_relationship:,
          biological_property: FactoryBot.create(
            :valid_biological_property, name:
          )
        )
      end

      ba = BiologicalAssociation.create!(
        biological_relationship:,
        biological_association_subject: otu,
        biological_association_object: other_otu
      )

      r = helper.simple_hash(BiologicalAssociation.where(id: ba.id)).first
      expect(r[:subject]).to eq(helper.label_for(otu))
      expect(r[:object]).to eq(helper.label_for(other_otu))
      expect(r[:biological_relationships]).to eq(biological_relationship.name)
      expect(r[:subject_properties].split(Export::Dwca::DELIMITER))
        .to contain_exactly('adult', 'female')
      expect(r[:object_properties]).to be_nil
      expect(r[:subject_genus]).to eq('')
    end
  end

end
