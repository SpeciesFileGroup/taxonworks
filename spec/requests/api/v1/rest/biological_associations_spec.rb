require 'rails_helper'

describe 'Api::V1::BiologicalAssociations', type: :request do
  include_context 'api context'

  let(:taxon_name) {
    Protonym.create!(
      name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus),
      parent: project.root_taxon_name, by: user, project:
    )
  }
  let(:otu) { FactoryBot.create(:valid_otu, taxon_name:, by: user, project:) }
  let(:specimen) { FactoryBot.create(:valid_specimen, by: user, project:) }
  let(:biological_relationship) {
    FactoryBot.create(:valid_biological_relationship, by: user, project:)
  }

  let!(:biological_association) {
    BiologicalAssociation.create!(
      biological_relationship:,
      biological_association_subject: specimen,
      biological_association_object: otu,
      by: user, project:
    )
  }

  let(:params) { { project_id: project.id } }

  context 'extended' do
    let(:path) { '/api/v1/biological_associations/extended' }

    context 'json' do
      before { get path, headers:, params: }

      it_behaves_like 'a successful response'

      it 'returns OTU and taxon name ids for each side' do
        row = JSON.parse(response.body).first
        expect(row).to include(
          'id' => biological_association.id,
          'subject_type' => 'CollectionObject',
          'subject_otu_id' => nil,
          'subject_taxon_name_id' => nil,
          'object_type' => 'Otu',
          'object_otu_id' => otu.id,
          'object_taxon_name_id' => taxon_name.id
        )
      end
    end

    context 'csv' do
      before { get "#{path}.csv", headers:, params: }

      it_behaves_like 'a successful response'

      it 'renders the header and a row' do
        header, row = CSV.parse(response.body, col_sep: "\t")
        expect(header)
          .to eq(Export::CSV::BiologicalAssociations::Extended::HEADERS.map(&:to_s))
        expect(row[header.index('object_otu_id')]).to eq(otu.id.to_s)
      end
    end
  end

  context 'simple' do
    let(:path) { '/api/v1/biological_associations/simple' }

    context 'json' do
      before { get path, headers:, params: }

      it_behaves_like 'a successful response'

      it 'returns a row' do
        expect(JSON.parse(response.body).size).to eq(1)
      end
    end

    context 'csv' do
      before { get "#{path}.csv", headers:, params: }

      it_behaves_like 'a successful response'

      it 'renders the header and a row' do
        header, row = CSV.parse(response.body, col_sep: "\t")
        expect(header)
          .to eq(Export::CSV::BiologicalAssociations::Simple::HEADERS.map(&:to_s))
        expect(row).to be_present
      end
    end
  end
end
