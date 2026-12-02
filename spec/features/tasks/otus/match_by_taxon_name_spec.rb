require 'rails_helper'

describe 'Match OTUs by taxon name task', type: :feature, group: :otu do
  context 'when signed in and a project is selected' do
    before { sign_in_user_and_select_project }

    context 'when I visit the task page', js: true do
      before { visit match_otu_by_taxon_name_task_path }

      specify 'a file over the size limit is refused before it\'s read' do
        # Over the real limit: the browser's is a copy of
        # Utilities::CSV::MAX_BYTES.
        drop_file('.text-file-drop-area', name: 'big.csv', size: Utilities::CSV::MAX_BYTES + 1024 * 1024)
        expect(page).to have_content("'big.csv' is 51 MB; files up to 50 MB can be loaded here")
        expect(page.find('.text-file-drop-area textarea').value).to eq('')
      end

      specify 'a file within it is read' do
        drop_file('.text-file-drop-area', name: 'names.csv', content: "scientificName\nAus bus\n")
        expect(page).to have_content('Loaded from: names.csv (1 rows)')
      end

      specify 'rows keep their own context past a row without a name, and a name with a line break' do
        drop_file(
          '.text-file-drop-area', name: 'names.csv',
          content: "scientificName,locality\nAus bus,first\n,second\n\"Cus\ndus\",third\nEus fus,fourth\n"
        )
        expect(page).to have_content('Loaded from: names.csv (4 rows)')
        click_button 'Process'

        rows = page.all('table tbody tr', minimum: 4)
        expect(rows[1]).to have_content('EMPTY')
        expect(rows[2]).to have_content('Cus dus')

        page.find('table tbody tr', text: 'Eus fus').find('button.circle-button').click
        expect(page).to have_content('fourth')
        expect(page).not_to have_content('third')
      end
    end
  end
end
