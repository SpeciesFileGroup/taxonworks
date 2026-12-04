require 'rails_helper'
# require 'support/shared_contexts/shared_geo'

describe 'Filter collection objects', type: :feature, group: [:geo, :collection_objects, :shared_geo], js: true do

  context 'when signed in and a project is selected' do
    before { sign_in_user_and_select_project }

    context 'when I visit the task page' do
      before { visit filter_collection_objects_task_path }

      specify 'find task title' do
        expect(page).to have_text('Filter collection objects')
      end
    end

    context 'Matching identifiers facet' do
      let!(:namespace) { Namespace.create!(name: 'Match identifiers test', short_name: 'MIT', by: @user) }

      # Created in this order so ids ascend: Q100, Q100-D01, Q200
      let!(:identifiers) do
        ['Q100', 'Q100-D01', 'Q200'].each do |identifier|
          specimen = Specimen.create!(by: @user, project: @project)
          Identifier::Local::CatalogNumber.create!(
            namespace:, identifier:, identifier_object: specimen, by: @user, project: @project
          )
        end
      end

      let(:facet) { find('h3', text: 'Matching identifiers').find(:xpath, '..') }

      # Matched identifiers in the order the result rows show them
      def listed_identifiers
        all('table tbody tr').map { |r| r.text[/MIT Q[\w-]+/] }.compact
      end

      def search_for(list)
        facet.find('textarea').set(list)
        click_button 'Filter'
      end

      before { visit filter_collection_objects_task_path }

      specify 'partial matching, match case, and sort as listed' do
        # Lowercase, with a blank line: case is ignored and blanks are skipped
        list = "mit q200\n\nmit q100"

        facet.choose('Partial')
        search_for(list)

        expect(page).to have_text('MIT Q100-D01')
        # Q100 and Q100-D01 tie on the second value, ties are ordered by id
        expect(listed_identifiers).to eq(['MIT Q200', 'MIT Q100', 'MIT Q100-D01'])

        # Clearing the list must not reset the options. Only Partial with
        # Match case finds just Q200: Exact finds nothing, ignoring case finds all.
        facet.check('Match case')
        # Keystrokes, `set('')` doesn't fire an input event for an empty value
        facet.find('textarea').send_keys([:control, 'a'], :backspace)
        expect(facet.find('textarea').value).to eq('')
        search_for("MIT Q2\n\nmit q100")

        expect(page).to have_no_text('MIT Q100')
        expect(listed_identifiers).to eq(['MIT Q200'])
      end
    end
  end
end
