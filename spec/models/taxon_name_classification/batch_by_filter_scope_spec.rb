require 'rails_helper'

describe TaxonNameClassification, type: :model, group: [:nomenclature] do
  include ActiveJob::TestHelper

  # As the factories' :parent_is_root trait, use the project's root when one exists
  let(:root) { TaxonName.find_by(project_id: Current.project_id, parent_id: nil) || FactoryBot.create(:root_taxon_name) }

  context '.batch_by_filter_scope' do
    let(:iczn_name) { FactoryBot.create(:valid_protonym) }
    let(:icn_name) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:icn, :genus), parent: root) }

    context ':set and :remove_gender' do
      let(:genus) { FactoryBot.create(:iczn_genus, parent: root) }
      let(:masculine) { 'TaxonNameClassification::Latinized::Gender::Masculine' }
      let(:feminine)  { 'TaxonNameClassification::Latinized::Gender::Feminine' }

      specify ':set records non-genus taxon names in not_updated' do
        species = Protonym.create!(name: 'aus', parent: genus, rank_class: Ranks.lookup(:iczn, :species))
        q = Queries::TaxonName::Filter.new(taxon_name_id: species.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :set,
          params: { type: masculine }
        )
        expect(r[:not_updated]).to include(species.id)
        expect(TaxonNameClassification.where(taxon_name: species).count).to eq(0)
        expect(r[:validation_errors].keys).to include(a_string_matching(/Gender is only applicable to genus names/))
      end

      specify ':set creates a gender classification when none exists' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :set,
          params: { type: masculine }
        )
        expect(
          TaxonNameClassification.where(taxon_name: genus, type: masculine).count
        ).to eq(1)
      end

      specify ':set updates an existing gender classification to the new type' do
        TaxonNameClassification.create!(taxon_name: genus, type: masculine)
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :set,
          params: { type: feminine }
        )
        expect(r[:updated].length).to eq(1)
        expect(r[:not_updated]).to be_empty
        expect(TaxonNameClassification.where(taxon_name: genus, type: feminine).count).to eq(1)
        expect(TaxonNameClassification.where(taxon_name: genus, type: masculine).count).to eq(0)
      end

      specify ':set skips the update (and its cached-name cascade) when the classification already has the requested gender' do
        existing = TaxonNameClassification.create!(taxon_name: genus, type: masculine)
        original_updated_at = existing.reload.updated_at
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :set,
          params: { type: masculine }
        )
        expect(r[:updated]).to eq([existing.id])
        expect(existing.reload.updated_at).to eq(original_updated_at)
      end

      specify ':set is a no-op and returns not_updated when type is invalid' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :set,
          params: { type: 'TaxonNameClassification::Iczn::Fossil' }
        )
        expect(TaxonNameClassification.where(taxon_name: genus).count).to eq(0)
        expect(r[:updated]).to be_empty
      end

      specify ':remove_gender deletes an existing gender classification' do
        TaxonNameClassification.create!(taxon_name: genus, type: masculine)
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_gender,
          params: {}
        )
        expect(TaxonNameClassification.where(taxon_name: genus, type: masculine).count).to eq(0)
      end

      specify ':remove_gender is a no-op when no gender classification exists' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        expect {
          TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :remove_gender,
            params: {}
          )
        }.not_to change(TaxonNameClassification, :count)
      end

      specify ':remove_gender accounts for every taxon name in the filter, without miscounting a no-op as updated' do
        TaxonNameClassification.create!(taxon_name: genus, type: masculine)
        other_genus = FactoryBot.create(:iczn_genus, name: 'Other', parent: root)
        q = Queries::TaxonName::Filter.new(taxon_name_id: [genus.id, other_genus.id])
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_gender,
          params: {}
        )
        expect(r[:total_attempted]).to eq(2)
        expect(r[:updated].length).to eq(1)
        expect(r[:not_updated]).to include(other_genus.id)
        expect(r[:validation_errors]).to be_empty
      end

      specify ':set async dispatches a job and creates the gender classification after processing' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: genus.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :set,
          params: { type: masculine },
          project_id: Project.first.id,
          user_id: User.first.id,
          async_cutoff: 0
        )
        expect(TaxonNameClassification.where(taxon_name: genus, type: masculine).count).to eq(0)
        perform_enqueued_jobs
        expect(TaxonNameClassification.where(taxon_name: genus, type: masculine).count).to eq(1)
      end
    end

    context ':add_status and :remove_status' do
      let(:invalid_type) { 'TaxonNameClassification::Iczn::Available::Invalid' }
      let(:nomen_dubium) { 'TaxonNameClassification::Iczn::Available::Valid::NomenDubium' }
      let(:fossil_type) { 'TaxonNameClassification::Iczn::Fossil' }
      let(:ichnotaxon_type) { 'TaxonNameClassification::Iczn::Fossil::Ichnotaxon' }

      specify ':add_status does not create a conflicting classification when a disjoint classification already exists' do
        existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: ichnotaxon_type)
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :add_status,
          params: { type: fossil_type }
        )
        expect(r[:not_updated]).to include(iczn_name.id)
        expect(r[:validation_errors]).to include('conflicts with an existing disjoint classification' => 1)
        expect(TaxonNameClassification.where(taxon_name: iczn_name, type: fossil_type).count).to eq(0)
        expect(TaxonNameClassification.where(taxon_name: iczn_name, type: ichnotaxon_type).count).to eq(1)
        expect(existing.reload).to be_persisted
      end

      specify ':remove_status leaves more specific forms of the status untouched' do
        TaxonNameClassification.create!(taxon_name: iczn_name, type: ichnotaxon_type)
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_status,
          params: { type: fossil_type }
        )
        expect(r[:not_updated]).to include(iczn_name.id)
        expect(TaxonNameClassification.where(taxon_name: iczn_name, type: ichnotaxon_type).count).to eq(1)
      end

      specify ':remove_status leaves disjoint but unrelated classifications of the same taxon name untouched' do
        nomen_nudum = 'TaxonNameClassification::Iczn::Unavailable::NomenNudum'
        available = 'TaxonNameClassification::Iczn::Available'
        TaxonNameClassification.create!(taxon_name: iczn_name, type: nomen_nudum)
        TaxonNameClassification.create!(taxon_name: iczn_name, type: available)
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_status,
          params: { type: nomen_nudum }
        )
        expect(TaxonNameClassification.where(taxon_name: iczn_name, type: nomen_nudum).count).to eq(0)
        expect(TaxonNameClassification.where(taxon_name: iczn_name, type: available).count).to eq(1)
      end

      specify ':remove_status of an ICZN status leaves the corresponding status of another code untouched' do
        icn_fossil = 'TaxonNameClassification::Icn::Fossil'
        TaxonNameClassification.create!(taxon_name: iczn_name, type: fossil_type)
        TaxonNameClassification.create!(taxon_name: icn_name, type: icn_fossil)
        q = Queries::TaxonName::Filter.new(taxon_name_id: [iczn_name.id, icn_name.id])
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_status,
          params: { type: fossil_type }
        )
        expect(TaxonNameClassification.where(taxon_name: iczn_name, type: fossil_type).count).to eq(0)
        expect(TaxonNameClassification.where(taxon_name: icn_name, type: icn_fossil).count).to eq(1)
      end

      specify ':add_status creates a classification of the given type' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :add_status,
          params: { type: invalid_type }
        )
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count
        ).to eq(1)
      end

      specify ':add_status is idempotent (and reported as updated) when the classification already exists' do
        existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :add_status,
          params: { type: invalid_type }
        )
        expect(r[:updated]).to eq([existing.id])
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count
        ).to eq(1)
      end

      specify ':add_status records a taxon name in not_updated when the nomenclature code does not match' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: icn_name.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :add_status,
          params: { type: invalid_type } # ICZN-only type used against an ICN name
        )
        expect(r[:not_updated]).to include(icn_name.id)
        expect(r[:validation_errors].keys).to include(a_string_matching(/nomenclatural code/))
        expect(TaxonNameClassification.where(taxon_name: icn_name).count).to eq(0)
      end

      specify ':add_status is a no-op when type is not a known classification' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :add_status,
          params: { type: 'NotARealClassification' }
        )
        expect(TaxonNameClassification.where(taxon_name: iczn_name).count).to eq(0)
        expect(r[:updated]).to be_empty
      end

      specify ':remove_status deletes an existing classification of the given type' do
        TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_status,
          params: { type: invalid_type }
        )
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count
        ).to eq(0)
      end

      specify ':remove_status leaves other classification types on the same taxon name untouched' do
        TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
        TaxonNameClassification.create!(taxon_name: iczn_name, type: nomen_dubium)
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_status,
          params: { type: invalid_type }
        )
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count
        ).to eq(0)
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: nomen_dubium).count
        ).to eq(1)
      end

      specify ':remove_status is a no-op when no classification of that type exists' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        expect {
          TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :remove_status,
            params: { type: invalid_type }
          )
        }.not_to change(TaxonNameClassification, :count)
      end

      specify ':remove_status accounts for every taxon name in the filter, without miscounting a no-op as updated' do
        TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
        other_name = FactoryBot.create(:valid_protonym)
        q = Queries::TaxonName::Filter.new(taxon_name_id: [iczn_name.id, other_name.id])
        r = TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :remove_status,
          params: { type: invalid_type }
        )
        expect(r[:total_attempted]).to eq(2)
        expect(r[:updated].length).to eq(1)
        expect(r[:not_updated]).to include(other_name.id)
        expect(r[:validation_errors]).to be_empty
      end

      specify ':add_status async dispatches a job and creates the classification after processing' do
        q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
        TaxonNameClassification.batch_by_filter_scope(
          filter_query: { 'taxon_name_query' => q.params },
          mode: :add_status,
          params: { type: invalid_type },
          project_id: Project.first.id,
          user_id: User.first.id,
          async_cutoff: 0
        )
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count
        ).to eq(0)
        perform_enqueued_jobs
        expect(
          TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count
        ).to eq(1)
      end

      context ':add_status with a citation' do
        let(:source) { FactoryBot.create(:valid_source) }

        specify 'attaches the citation to a newly created status' do
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12' } }
          )
          classification = TaxonNameClassification.find_by(taxon_name: iczn_name, type: invalid_type)
          expect(classification.citations.count).to eq(1)
          expect(classification.citations.first.source_id).to eq(source.id)
          expect(classification.citations.first.pages).to eq('12')
        end

        specify 'attaches the citation to a status that already existed' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          r = TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12' } }
          )
          expect(r[:updated]).to eq([existing.id])
          expect(existing.citations.reload.count).to eq(1)
          expect(existing.citations.first.source_id).to eq(source.id)
        end

        specify 'tolerates a citation with the same source and pages already existing on the status' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          existing.citations.create!(source_id: source.id, pages: '12')
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          r = TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12' } }
          )
          expect(r[:updated]).to eq([existing.id])
          expect(existing.citations.reload.count).to eq(1)
          expect(r[:validation_errors]).to be_empty
        end

        specify 'tolerates a citation with the same source and no pages already existing on the status when blank pages are requested' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          existing.citations.create!(source_id: source.id)
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          r = TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '' } }
          )
          expect(r[:updated]).to eq([existing.id])
          expect(existing.citations.reload.count).to eq(1)
          expect(r[:validation_errors]).to be_empty
        end

        specify 'reports not_updated, rather than silently no-op, when only is_original differs from an existing citation with the same source and pages' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          existing.citations.create!(source_id: source.id, pages: '12')
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          r = TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12', is_original: true } }
          )
          expect(r[:updated]).to be_empty
          expect(r[:not_updated]).to include(iczn_name.id)
          expect(existing.citations.reload.count).to eq(1)
          expect(existing.citations.first.is_original).to be_falsey
          expect(r[:validation_errors].keys).to include(a_string_matching(/different 'original' flag for taxon name id #{iczn_name.id}\b/))
        end

        specify 'reports not_updated, rather than silently no-op, when requesting is_original: false against an existing original citation with the same source and pages' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          existing.citations.create!(source_id: source.id, pages: '12', is_original: true)
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          r = TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12', is_original: false } }
          )
          expect(r[:updated]).to be_empty
          expect(r[:not_updated]).to include(iczn_name.id)
          expect(existing.citations.reload.count).to eq(1)
          expect(existing.citations.first.is_original).to be true
          expect(r[:validation_errors].keys).to include(a_string_matching(/different 'original' flag for taxon name id #{iczn_name.id}\b/))
        end

        specify 'reports not_updated (and why) when the citation fails for a reason other than the tolerated duplicate, leaving the classification in place' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          other_source = FactoryBot.create(:valid_source)
          existing.citations.create!(source_id: other_source.id, pages: '1', is_original: true)

          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          r = TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12', is_original: true } }
          )

          expect(r[:updated]).to be_empty
          expect(r[:not_updated]).to include(iczn_name.id)
          expect(TaxonNameClassification.where(taxon_name: iczn_name, type: invalid_type).count).to eq(1)
          expect(existing.citations.reload.count).to eq(1)
          expect(r[:validation_errors].keys).to include(a_string_matching(/can only be assigned once per object/))
        end

        specify 'a citation with different pages is added alongside an existing citation' do
          existing = TaxonNameClassification.create!(taxon_name: iczn_name, type: invalid_type)
          existing.citations.create!(source_id: source.id, pages: '12')
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '34' } }
          )
          expect(existing.citations.reload.count).to eq(2)
        end

        specify 'is skipped when no source_id is provided' do
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { pages: '12' } }
          )
          classification = TaxonNameClassification.find_by(taxon_name: iczn_name, type: invalid_type)
          expect(classification.citations.count).to eq(0)
        end

        specify 'async attaches the citation after the job processes' do
          q = Queries::TaxonName::Filter.new(taxon_name_id: iczn_name.id)
          TaxonNameClassification.batch_by_filter_scope(
            filter_query: { 'taxon_name_query' => q.params },
            mode: :add_status,
            params: { type: invalid_type, citation: { source_id: source.id, pages: '12' } },
            project_id: Project.first.id,
            user_id: User.first.id,
            async_cutoff: 0
          )
          perform_enqueued_jobs
          classification = TaxonNameClassification.find_by(taxon_name: iczn_name, type: invalid_type)
          expect(classification.citations.count).to eq(1)
          expect(classification.citations.first.source_id).to eq(source.id)
        end
      end
    end
  end
end
