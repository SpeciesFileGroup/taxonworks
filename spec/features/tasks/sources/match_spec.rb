require 'rails_helper'

describe 'Match sources task', type: :feature, group: :sources do

  context 'when signed in and a project is selected' do
    before { sign_in_user_and_select_project }

    context 'when I visit the task page' do
      before { visit match_sources_task_path }

      specify 'page loads without 404' do
        expect(page).to have_content('Match sources')
      end

      # The browser's limit is a copy of Utilities::CSV::MAX_BYTES
      # (DELIMITED_TEXT_MAX_BYTES); the file only reports a size over it.
      specify 'a file over the size limit is refused before it\'s read', js: true do
        drop_file('.text-file-drop-area', name: 'big.csv', size: Utilities::CSV::MAX_BYTES + 1024 * 1024)
        expect(page).to have_content("'big.csv' is 51 MB; files up to 50 MB can be loaded here")
        expect(page.find('.text-file-drop-area textarea').value).to eq('')
      end

      # The browser's limit is a copy of Match::Source::InputRow::MAX_LENGTH.
      specify 'a row with a field over the length limit isn\'t matched', js: true do
        too_long = 'x' * (Match::Source::InputRow::MAX_LENGTH + 1)
        drop_file('.text-file-drop-area', name: 'long.csv', content: "authors,title\nSmit,short\nSmit,#{too_long}\n")
        click_button 'Process'
        expect(page).to have_content('Row 2: title')
        expect(page).to have_button('Process')
      end
    end

    specify 'the match requirements follow the options', js: true do
      visit match_sources_task_path
      expect(page).to have_css('.requirements li', text: 'the year is the same')
      choose '±1'
      expect(page).to have_css('.requirements li', text: 'the year is within ±1')
    end

    context 'with results', js: true do
      before do
        Source::Bibtex.create!(
          bibtex_type: 'article', author: 'Smit, F.G.A.M.', year: 1953,
          title: 'New fleas from New Guinea', by: @user
        )
        Source::Bibtex.create!(
          bibtex_type: 'article', author: 'Smit, F.G.A.M.', year: 1954,
          title: 'More fleas', by: @user
        )
        visit match_sources_task_path
        page.find('.text-file-drop-area textarea')
          .set("authors\tyear\nSmit, F.G.A.M.\t1953")
        click_button 'Process'
      end

      specify 'a chip says how its field compares' do
        expect(page).to have_css('.check-chip[title="Year: Same year"]')
      end

      # Judged again in the browser, without matching again.
      specify 'an option change applies at once' do
        expect(page).to have_css('.v-badge', text: 'Matched')
        choose '±1'
        expect(page).to have_css('.v-badge', text: 'Ambiguous')
        expect(page).to have_no_button('Re-match')
      end
    end
  end
end
