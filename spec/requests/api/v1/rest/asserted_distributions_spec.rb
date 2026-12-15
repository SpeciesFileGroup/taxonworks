require 'rails_helper'

describe 'Api::V1::AssertedDistributions', type: :request do
  include_context 'api context'

  let(:family) {
    Protonym.create!(
      name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family),
      parent: project.root_taxon_name, by: user, project:
    )
  }
  let(:genus) {
    Protonym.create!(
      name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus),
      parent: family, by: user, project:
    )
  }
  let(:otu) { FactoryBot.create(:valid_otu, taxon_name: genus, by: user, project:) }
  let(:earth) {
    FactoryBot.create(:earth_geographic_area,
      geographic_area_type: GeographicAreaType.create!(name: 'Planet', by: user),
      by: user)
  }
  let(:geographic_area) {
    FactoryBot.create(:valid_geographic_area,
      parent: earth,
      geographic_area_type: FactoryBot.create(:valid_geographic_area_type, by: user),
      by: user)
  }
  let(:source) { FactoryBot.create(:valid_source, by: user) }

  let!(:asserted_distribution) {
    AssertedDistribution.create!(
      asserted_distribution_object: otu,
      asserted_distribution_shape: geographic_area,
      origin_citation_attributes: { source:, by: user, project: },
      by: user, project:
    )
  }

  let!(:biological_association_asserted_distribution) {
    biological_association = BiologicalAssociation.create!(
      biological_relationship:
        FactoryBot.create(:valid_biological_relationship, by: user, project:),
      biological_association_subject:
        FactoryBot.create(:valid_specimen, by: user, project:),
      biological_association_object: otu,
      by: user, project:
    )

    AssertedDistribution.create!(
      asserted_distribution_object: biological_association,
      asserted_distribution_shape: geographic_area,
      origin_citation_attributes: { source:, by: user, project: },
      by: user, project:
    )
  }

  context 'index' do
    let(:path) { '/api/v1/asserted_distributions' }

    context 'without extend[]=taxonomy' do
      before { get path, headers:, params: { project_id: project.id } }

      it_behaves_like 'a successful response'

      it 'does not include taxonomy' do
        expect(JSON.parse(response.body).map { |r| r.key?('taxonomy') }.uniq).to eq([false])
      end
    end

    context 'with extend[]=taxonomy' do
      before {
        get path, headers:, params: { project_id: project.id, extend: ['taxonomy'] }
      }

      it_behaves_like 'a successful response'

      it 'includes the taxonomy of an OTU object' do
        row = JSON.parse(response.body).find { |r| r['id'] == asserted_distribution.id }
        expect(row['taxonomy']['family']).to eq('Aidae')
        expect(row['taxonomy']['genus']).to eq('Aus')
      end

      it 'does not include taxonomy for a non-OTU object' do
        row = JSON.parse(response.body)
          .find { |r| r['id'] == biological_association_asserted_distribution.id }
        expect(row).not_to have_key('taxonomy')
      end
    end
  end

  context 'show with extend[]=taxonomy' do
    before {
      get "/api/v1/asserted_distributions/#{asserted_distribution.id}",
        headers:, params: { project_id: project.id, extend: ['taxonomy'] }
    }

    it_behaves_like 'a successful response'

    it 'includes the taxonomy of an OTU object' do
      expect(JSON.parse(response.body)['taxonomy']['family']).to eq('Aidae')
    end
  end
end
