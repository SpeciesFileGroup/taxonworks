require 'rails_helper'

describe 'Tasks::Shared::DelimitedTextController', type: :request do
  let(:password) { 'abcD123!' }

  let!(:user) {
    User.create!(name: 'Pat User', email: 'user@example.com', password:,
      password_confirmation: password, self_created: true, is_administrator: true)
  }

  let!(:project) {
    Project.create!(name: 'My Project', creator: user, updater: user, without_root_taxon_name: true)
  }

  let(:body) { JSON.parse(response.body) }

  before do
    post '/sessions', params: { session: { email: user.email, password: } }
    get "/projects/#{project.id}/select"
  end

  def post_json(path, params)
    post path, params: params.to_json,
      headers: { 'CONTENT_TYPE' => 'application/json', 'ACCEPT' => 'application/json' }
  end

  specify 'parse: rows, and whether there are more than max_rows' do
    post_json '/tasks/shared/delimited_text/parse.json', { delimited_text: "a\n1\n2\n3", max_rows: 2 }
    expect(body).to eq('headers' => ['a'], 'rows' => [{ 'a' => '1' }, { 'a' => '2' }], 'more' => true)
  end

  specify 'parse_lines: lines, and whether there are more than max_rows' do
    post_json '/tasks/shared/delimited_text/parse_lines.json', { delimited_text: "a\nb\nc", max_rows: 2 }
    expect(body).to eq('lines' => %w{a b}, 'more' => true)
  end

  specify 'without max_rows, all of them' do
    post_json '/tasks/shared/delimited_text/parse_lines.json', { delimited_text: "a\nb\nc" }
    expect(body).to eq('lines' => %w{a b c}, 'more' => false)
  end

  specify 'a max_rows that isn\'t a number is ignored' do
    post_json '/tasks/shared/delimited_text/parse_lines.json', { delimited_text: "a\nb\nc", max_rows: [1] }
    expect(body).to eq('lines' => %w{a b c}, 'more' => false)
  end

  context 'over the size limit' do
    before { stub_const('Utilities::CSV::MAX_BYTES', 100) }

    specify 'text over MAX_BYTES is refused' do
      post_json '/tasks/shared/delimited_text/parse_lines.json', { delimited_text: 'x' * 101 }
      expect(response).to have_http_status(:content_too_large)
      expect(body['base'].first).to match(/over 100 Bytes/)
    end
  end
end
