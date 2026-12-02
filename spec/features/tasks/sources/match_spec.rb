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

    context 'the match endpoint' do
      let!(:source) do
        Source::Bibtex.create!(
          bibtex_type: 'article', author: 'Smit, F.G.A.M.', year: 1953,
          title: 'New fleas from New Guinea', by: @user
        )
      end

      let!(:other_source) do
        Source::Bibtex.create!(
          bibtex_type: 'article', author: 'Smit, F.G.A.M.', year: 1954,
          title: 'More fleas', by: @user
        )
      end

      let(:result) { JSON.parse(page.body) }

      let(:candidate_ids) do
        result.first['candidates'].map { |c| c['source']['id'] }
      end

      # The browser client sends this via ajaxCall; page.driver.post does not.
      def post_match(**params)
        visit match_sources_task_path
        token = page.find('meta[name="csrf-token"]', visible: false)[:content]

        page.driver.post(
          match_sources_path(format: :json),
          {
            rows: [{ authors: 'Smit, F.G.A.M.', year: '1953' }], **params
          },
          { 'HTTP_X_CSRF_TOKEN' => token }
        )
      end

      specify 'returns candidates per row' do
        post_match
        expect(candidate_ids).to include(source.id, other_source.id)
      end

      # The task judges them under the user's options (evaluate.js).
      specify 'returns how each candidate compares, not a judgment' do
        post_match
        c = result.first['candidates'].find { |x| x['source']['id'] == other_source.id }
        expect(c).to include('year_difference' => 1, 'first_author_exact' => true)
        expect(result.first.keys).not_to include('status')
      end

      specify 'restrict_to a Source filter link' do
        post_match(
          restrict_to: "/tasks/sources/filter?source_id[]=#{other_source.id}"
        )
        expect(candidate_ids).to eq([other_source.id])
      end

      specify 'restrict_to a Source filter link with limit_to_project' do
        ProjectSource.create!(source:, project: @project, by: @user)
        post_match(
          restrict_to: '/tasks/sources/filter?' \
            "source_id[]=#{source.id}&source_id[]=#{other_source.id}",
          limit_to_project: 'true'
        )
        expect(candidate_ids).to eq([source.id])
      end

      specify 'restrict_to a link without Source filter params' do
        post_match(restrict_to: '/tasks/sources/filter?per=50')
        expect(page.status_code).to eq(422)
      end

      specify 'restrict_to a link that can\'t be read' do
        post_match(restrict_to: 'source_id[]=1&source_id[a]=2')
        expect(page.status_code).to eq(422)
      end

      specify 'a row field longer than InputRow::MAX_LENGTH is refused' do
        too_long = 'x' * (Match::Source::InputRow::MAX_LENGTH + 1)
        post_match(rows: [{ year: '1953' }, { verbatim: too_long }])
        expect(page.status_code).to eq(422)
      end

      specify 'a row field of InputRow::MAX_LENGTH is matched' do
        longest = 'x' * Match::Source::InputRow::MAX_LENGTH
        post_match(rows: [{ authors: 'Smit, F.G.A.M.', year: '1953', title: longest }])
        expect(page.status_code).to eq(200)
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
