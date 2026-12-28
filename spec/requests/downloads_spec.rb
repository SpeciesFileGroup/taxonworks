require 'rails_helper'

RSpec.describe 'Project downloads', type: :request do
  include Features::AuthenticationHelpers

  it 'resumes a private file in the selected project' do
    spin_up_project_and_users
    post sessions_path, params: { session: { email: @user.email, password: @password } }
    get select_project_path(@project)
    download = FactoryBot.create(:valid_download, project: @project, by: @user, is_public: false)

    get file_download_path(download), headers: { 'Range' => 'bytes=5-' }
    expect(response).to have_http_status(:partial_content)
    expect(response.body.b).to eq(File.binread(download.file_path).byteslice(5..))
    expect(download.reload.times_downloaded).to eq(0)
  end
end
