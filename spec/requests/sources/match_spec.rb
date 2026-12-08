require 'rails_helper'

# The endpoint behind the Match sources task.
describe 'SourcesController#match', type: :request do
  let(:password) { 'abcD123!' }

  let!(:user) {
    User.create!(name: 'Pat User', email: 'user@example.com', password:,
      password_confirmation: password, self_created: true, is_administrator: true)
  }

  let!(:project) {
    Project.create!(name: 'My Project', creator: user, updater: user, without_root_taxon_name: true)
  }

  let!(:source) do
    Source::Bibtex.create!(
      bibtex_type: 'article', author: 'Smit, F.G.A.M.', year: 1953,
      title: 'New fleas from New Guinea', by: user
    )
  end

  let!(:other_source) do
    Source::Bibtex.create!(
      bibtex_type: 'article', author: 'Smit, F.G.A.M.', year: 1954,
      title: 'More fleas', by: user
    )
  end

  let(:result) { JSON.parse(response.body) }

  let(:candidate_ids) do
    result.first['candidates'].map { |c| c['source']['id'] }
  end

  before do
    post '/sessions', params: { session: { email: user.email, password: } }
    get "/projects/#{project.id}/select"
  end

  # As the task sends it.
  def post_match(**params)
    post '/sources/match.json',
      params: { rows: [{ authors: 'Smit, F.G.A.M.', year: '1953' }], **params }.to_json,
      headers: { 'CONTENT_TYPE' => 'application/json', 'ACCEPT' => 'application/json' }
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
    ProjectSource.create!(source:, project:, by: user)
    post_match(
      restrict_to: '/tasks/sources/filter?' \
        "source_id[]=#{source.id}&source_id[]=#{other_source.id}",
      limit_to_project: 'true'
    )
    expect(candidate_ids).to eq([source.id])
  end

  specify 'restrict_to a link without Source filter params' do
    post_match(restrict_to: '/tasks/sources/filter?per=50')
    expect(response.status).to eq(422)
  end

  specify 'restrict_to a link that can\'t be read' do
    post_match(restrict_to: 'source_id[]=1&source_id[a]=2')
    expect(response.status).to eq(422)
  end

  specify 'a row field longer than InputRow::MAX_LENGTH is refused' do
    too_long = 'x' * (Match::Source::InputRow::MAX_LENGTH + 1)
    post_match(rows: [{ year: '1953' }, { verbatim: too_long }])
    expect(response.status).to eq(422)
  end

  specify 'a row field of InputRow::MAX_LENGTH is matched' do
    longest = 'x' * Match::Source::InputRow::MAX_LENGTH
    post_match(rows: [{ authors: 'Smit, F.G.A.M.', year: '1953', title: longest }])
    expect(response.status).to eq(200)
  end
end
