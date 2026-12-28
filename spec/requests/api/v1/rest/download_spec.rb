require 'rails_helper'

describe 'Api::V1::Downloads', type: :request do
  context 'download file' do
    include_context 'api context'

    let(:download) { FactoryBot.create(:valid_download, project: project, by: user, is_public: true) }
    let(:url) { "/api/v1/downloads/#{download.id}/file?project_token=#{project.api_access_token}" }
    let(:bytes) { File.binread(download.file_path) }

    it 'reconstructs a download without counting the resume as a second download' do
      head url, headers: { 'Range' => 'bytes=10-' }
      expect(response).to have_http_status(:ok)
      expect(response.body).to be_empty
      expect(response.headers['Content-Length']).to eq(bytes.size.to_s)
      expect(response.headers['Accept-Ranges']).to eq('bytes')
      etag = response.headers['ETag']
      expect(etag).to eq(%("#{Digest::SHA256.hexdigest(bytes)}"))
      expect(download.reload.times_downloaded).to eq(0)

      get url, headers: { 'Range' => 'bytes=0-9' }
      expect(response).to have_http_status(:partial_content)
      expect(response.headers['Content-Range']).to eq("bytes 0-9/#{bytes.size}")
      expect(response.headers['Content-Length']).to eq('10')
      expect(response.headers['Content-Disposition']).to include(download.filename)
      first = response.body.b
      expect(first).to eq(bytes.byteslice(0, 10))

      get url, headers: { 'Range' => 'bytes=10-', 'If-Range' => etag }
      expect(response).to have_http_status(:partial_content)
      expect(response.headers['ETag']).to eq(etag)
      expect(first + response.body.b).to eq(bytes)
      expect(download.reload.times_downloaded).to eq(1)
    end

    it 'serves suffixes and clamps the end to the file size' do
      ['bytes=-5', "bytes=#{bytes.size - 5}-#{bytes.size + 100}"].each do |range|
        get url, headers: { 'Range' => range }
        expect(response).to have_http_status(:partial_content)
        expect(response.body.b).to eq(bytes.byteslice(-5, 5))
      end
    end

    it 'reports an unsatisfiable range without counting a download' do
      get url, headers: { 'Range' => "bytes=#{bytes.size}-" }
      expect(response.status).to eq(416)
      expect(response.headers['Content-Range']).to eq("bytes */#{bytes.size}")
      expect(response.body).to be_empty
      expect(download.reload.times_downloaded).to eq(0)
    end

    it 'ignores malformed and multipart ranges' do
      ['bytes=abc-9', 'bytes=5-2', 'bytes=0-2,4-6'].each do |range|
        get url, headers: { 'Range' => range }
        expect(response).to have_http_status(:ok)
        expect(response.body.b).to eq(bytes)
      end
    end

    it 'sends the full file when the validator cannot be verified' do
      download.update_column(:sha2, nil)
      get url, headers: { 'Range' => 'bytes=10-', 'If-Range' => '"old"' }
      expect(response).to have_http_status(:ok)
      expect(response.body.b).to eq(bytes)
    end

    it 'keeps private downloads inaccessible' do
      download.update_column(:is_public, false)
      get url, headers: { 'Range' => 'bytes=10-' }
      expect(response).to have_http_status(:not_found)
    end

    it 'preserves the unavailable response for expired files' do
      download.update_column(:expires, 1.day.ago)
      get url, headers: { 'Range' => 'bytes=10-' }
      expect(response.parsed_body).to eq('success' => false)
    end
  end

  context 'Download::DwcArchive::Complete' do
    include_context 'api context'

    specify 'complete download must be public to create' do
      get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

      expect(response.status).to eq(403)
    end

    context 'complete download is public' do
      before(:each) {
        project.set_complete_dwc_download_is_public(true)
        project.set_complete_dwc_eml_preferences(
          '<alternateIdentifier>ABC123</alternateIdentifier>\n<title xmlns:lang="en">Polka funk</title>',
          '<metadata>\n  <gbif>\n    <dateStamp></dateStamp>\n    <emojiForTheSoul>:D</emojiForTheSoul>  </gbif>\n</metadata>'
        )
      }

      specify 'download fails when no download exists yet' do
        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}", headers: headers

        expect(response.status).to eq(422)
      end

      specify 'download succeeds after download has been built' do
        # Using this in place of Current/session info so that controllers can
        # create the download when requested.
        allow_any_instance_of(ApplicationController).to receive(:sessions_current_user).and_return(user)
allow_any_instance_of(ApplicationController).to receive(:sessions_current_project_id).and_return(project.id)
        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

        perform_enqueued_jobs

        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

        expect(response.status).to eq(200)
        archive = response.body.b
        url = "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"
        get url, headers: { 'Range' => 'bytes=10-', 'If-Range' => response.headers.fetch('ETag') }
        expect(response).to have_http_status(:partial_content)
        expect(response.body.b).to eq(archive.byteslice(10..))
        expect(Download::DwcArchive::Complete.first.times_downloaded).to eq(1)

        get url, headers: { 'Range' => 'bytes=10-', 'If-Range' => '"previous-archive"' }
        expect(response).to have_http_status(:ok)
        expect(response.body.b).to eq(archive)
      end

      specify 'pupal download is created when existing is aged out' do
        # Using this in place of Current/session info so that controllers can
        # create the download when requested.
        allow_any_instance_of(ApplicationController).to receive(:sessions_current_user).and_return(user)
allow_any_instance_of(ApplicationController).to receive(:sessions_current_project_id).and_return(project.id)
        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

        perform_enqueued_jobs

        project.set_complete_dwc_download_max_age(0)

        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

        expect(response.status).to eq(200) # the old one is returned
        expect(Download::DwcArchive::PupalComplete.count).to eq(1) # a new one is started
      end

      specify 'pupal download replaces existing when existing is aged out' do
        # Using this in place of Current/session info so that controllers can
        # create the download when requested.
        allow_any_instance_of(ApplicationController).to receive(:sessions_current_user).and_return(user)
allow_any_instance_of(ApplicationController).to receive(:sessions_current_project_id).and_return(project.id)
        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

        perform_enqueued_jobs
        original_id = Download::DwcArchive::Complete.first.id

        project.set_complete_dwc_download_max_age(0)

        get "/api/v1/downloads/dwc_archive_complete?project_token=#{project.api_access_token}"

        perform_enqueued_jobs

        expect(Download::DwcArchive::PupalComplete.count).to eq(0)
        expect(Download::DwcArchive::Complete.count).to eq(1)
        expect(Download::DwcArchive::Complete.first.id).not_to eq(original_id)
      end
    end
  end
end
