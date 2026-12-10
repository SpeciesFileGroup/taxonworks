require 'rails_helper'

describe 'GeographicAreas', type: :feature do
  let(:page_title) { 'Geographic areas' }
  let(:index_path) { geographic_areas_path }

  it_behaves_like 'a_login_required_controller'

  context 'signed in as a user, with some records created' do

    before do
      sign_in_user_and_select_project
      a = factory_bot_create_for_user(:valid_geographic_area_type, @user)

      (0..2).each do |i|
        FactoryBot.create(:valid_geographic_area, geographic_area_type: a, by: @user)
      end
    end

    describe 'GET /geographic_areas' do
      before { visit geographic_areas_path }
      it_behaves_like 'a_data_model_with_standard_index', true # <- this true says "no new link"
    end

    describe 'GET /geographic_areas/list' do
      before { visit list_geographic_areas_path }

      it_behaves_like 'a_data_model_with_standard_list_and_records_created'
    end

    describe 'GET /geographic_areas/n' do
      before { visit geographic_area_path(GeographicArea.second) }
      it_behaves_like 'a_data_model_with_standard_show'
    end

    describe 'GET /geographic_areas/n radial annotator', js: true do
      let(:geographic_area) { GeographicArea.second }
      let(:radial_mount) { "[data-radial-annotator=\"true\"][data-global-id=\"#{geographic_area.to_global_id}\"]" }
      let(:radial_button) { 'button[aria-label="Radial annotator"]' }

      before { visit geographic_area_path(geographic_area) }

      specify 'the radial annotator is mounted' do
        within(radial_mount) do
          expect(page).to have_css(radial_button)
        end
      end

      specify 'clicking the radial annotator opensGeographicArea.is_community it with its menu' do
        within(radial_mount) do
          find(radial_button).click
        end

        within('.radial-annotator') do
          expect(page).to have_css('svg.svg-radial-menu')
          expect(page).to have_text(/Alternate\s*values/) # SVG tspans may drop the space
          expect(page).to have_text('Identifiers')
        end
      end
    end
  end
end
