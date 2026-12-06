require 'rails_helper'

describe TaxonName, type: :model, group: [:nomenclature] do

  context '#destroy' do
    let(:root1) { FactoryBot.create(:root_taxon_name) }

    context 'without children' do

      specify 'target is not a #leaf?' do
        expect(root1.leaf?).to be_truthy
      end

      specify 'record can be destroyed' do
        expect(root1.destroy).to be_truthy
      end
    end

    context 'with children' do
      let!(:child) { Protonym.create!(name: 'Destroyidae', parent: root1, rank_class: Ranks.lookup(:iczn, :family)) }

      before {
        root1.reload # child has been created in let!()
        root1.destroy
      }

      specify 'target is not a #leaf?' do
        expect(root1.leaf?).to be_falsey
      end

      specify 'record can not destroyed' do
        expect(root1.destroyed?).to be_falsey
      end

      specify 'errors are added to base' do
        expect(root1.errors[:base]).to be_truthy
      end
    end

  end

  specify 'no exception when destroying taxon name with taxon name classification' do
    tn = FactoryBot.create(:valid_taxon_name)
    tnc = TaxonNameClassification::Iczn::Unavailable::NomenNudum.create!(taxon_name: tn)

    expect(tn.destroy).to be_truthy
  end

  context '#destroy with OTU' do
    let(:root) { FactoryBot.create(:root_taxon_name) }
    let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }

    context 'when TaxonName has one OTU with no related data' do
      let!(:otu) { Otu.create!(taxon_name: family) }

      specify 'destroys both the OTU and TaxonName' do
        expect {
          family.destroy
        }.to change(TaxonName, :count).by(-1).and change(Otu, :count).by(-1)
      end

      specify 'returns truthy' do
        expect(family.destroy).to be_truthy
      end
    end

    context 'when TaxonName has one OTU with related data (citation)' do
      let!(:otu) { Otu.create!(taxon_name: family) }
      let!(:citation) { otu.citations.create!(source: FactoryBot.create(:valid_source)) }

      specify 'does not destroy the TaxonName' do
        expect {
          family.destroy
        }.not_to change(TaxonName, :count)
      end

      specify 'does not destroy the OTU' do
        expect {
          family.destroy
        }.not_to change(Otu, :count)
      end

      specify 'returns falsey with error about otus' do
        expect(family.destroy).to be_falsey
        expect(family.errors.full_messages.join).to include('otus')
      end
    end

    context 'when OTU is in frequently-used associations' do
      let!(:otu) { Otu.create!(taxon_name: family) }

      context 'OTU in BiologicalAssociation' do
        let!(:ba) { FactoryBot.create(:valid_biological_association, biological_association_subject: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in TaxonDetermination' do
        let!(:td) { FactoryBot.create(:valid_taxon_determination, otu: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in AssertedDistribution' do
        let!(:ad) { FactoryBot.create(:valid_asserted_distribution, asserted_distribution_object: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in LoanItem' do
        let!(:loan_item) { FactoryBot.create(:valid_loan_item, loan_item_object: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in CommonName' do
        let!(:common_name) { FactoryBot.create(:valid_common_name, otu: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in Content' do
        let!(:content) { FactoryBot.create(:valid_content, otu: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in Lead' do
        let!(:lead) { FactoryBot.create(:valid_lead, otu: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in LeadItem' do
        let!(:lead_item) { FactoryBot.create(:valid_lead_item, otu: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in AnatomicalPart' do
        let!(:anatomical_part) { FactoryBot.create(:valid_anatomical_part, ancestor: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in DataAttribute' do
        let!(:data_attribute) { FactoryBot.create(:valid_data_attribute, attribute_subject: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in Depiction' do
        let!(:depiction) { FactoryBot.create(:valid_depiction, depiction_object: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in Observation' do
        let!(:observation) { FactoryBot.create(:valid_observation, observation_object: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in Conveyance' do
        let!(:conveyance) { FactoryBot.create(:valid_conveyance, conveyance_object: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end

      context 'OTU in Role' do
        let!(:role) { FactoryBot.create(:valid_role, type: 'AttributionCreator', role_object: otu) }

        specify 'does not destroy OTU' do
          expect {
            family.destroy
          }.not_to change(Otu, :count)
        end

        specify 'does not destroy TaxonName' do
          expect {
            family.destroy
          }.not_to change(TaxonName, :count)
        end
      end
    end

    context 'when TaxonName has multiple OTUs' do
      let!(:otu1) { Otu.create!(taxon_name: family) }
      let!(:otu2) { Otu.create!(taxon_name: family) }

      specify 'does not destroy the TaxonName' do
        expect {
          family.destroy
        }.not_to change(TaxonName, :count)
      end

      specify 'does not destroy any OTUs' do
        expect {
          family.destroy
        }.not_to change(Otu, :count)
      end
    end

    context 'when OTU is empty but TaxonName has another blocker (relationship)' do
      let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
      let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
      let(:other_species) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
      let!(:otu) { Otu.create!(taxon_name: species) }
      let!(:relationship) {
        TaxonNameRelationship::Iczn::Invalidating.create!(
          subject_taxon_name: other_species,
          object_taxon_name: species
        )
      }

      specify 'does not destroy the TaxonName' do
        expect {
          species.destroy
        }.not_to change(TaxonName, :count)
      end

      specify 'OTU is destroyed then restored when transaction rolls back' do
        destroyed_otu_ids = []
        allow_any_instance_of(Otu).to receive(:destroy!).and_wrap_original do |method, *args|
          destroyed_otu_ids << method.receiver.id
          method.call(*args)
        end

        species.destroy

        expect(destroyed_otu_ids).to include(otu.id) # OTU destroy! was called
        expect(Otu.exists?(otu.id)).to be true       # but rolled back
      end

      specify 'returns error about relationships, not otus' do
        species.destroy
        expect(species.errors.full_messages.join).to include('relationships')
        expect(species.errors.full_messages.join).not_to include('otus')
      end
    end
  end

end
