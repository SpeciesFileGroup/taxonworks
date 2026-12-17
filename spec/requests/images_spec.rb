require 'rails_helper'

describe 'Image file serving', type: :request, group: [:images] do
  include_context 'api context'

  let!(:image) { FactoryBot.create(:valid_image, project:, by: user) }
  let(:sha) { image.sha }
  let(:original_bytes) { File.binread(Rails.root + 'spec/files/images/tiny.png') }

  def follow(location)
    get URI(location).request_uri
    response
  end

  # Served directly. Caches may store it (the bytes for a sha never change), but must revalidate
  # on every use, so a changed token, or a removed image, stops being served. Revalidations
  # of still valid requests are a (bodiless) 304.
  context 'api sha file' do
    let(:original_url) { "/api/v1/images/file/sha/#{sha}?project_token=#{project.api_access_token}" }

    specify 'original is served directly' do
      get original_url
      expect(response.status).to eq(200)
      expect(response.body.b).to eq(original_bytes)
      expect(response.media_type).to eq('image/png')
    end

    specify 'thumb is a png variant' do
      get "/api/v1/images/file/sha/#{sha}/thumb?project_token=#{project.api_access_token}"
      expect(response.status).to eq(200)
      expect(Marcel::MimeType.for(StringIO.new(response.body))).to eq('image/png')
    end

    specify 'medium is a jpeg variant' do
      get "/api/v1/images/file/sha/#{sha}/medium?project_token=#{project.api_access_token}"
      expect(response.status).to eq(200)
      expect(Marcel::MimeType.for(StringIO.new(response.body))).to eq('image/jpeg')
    end

    specify 'is displayed inline' do
      get original_url
      expect(response.headers['Content-Disposition']).to start_with('inline')
    end

    specify 'may be stored, including by shared caches, but must always be revalidated' do
      get original_url
      expect(response.headers['Cache-Control']).to include('public', 'no-cache')
      expect(response.headers['Cache-Control']).not_to include('immutable')
      expect(response.headers['Cache-Control']).not_to match(/max-age=[1-9]/)
      expect(response.headers['ETag']).to be_present
    end

    specify 'a revalidation is not modified' do
      get original_url
      get original_url, headers: { 'If-None-Match' => response.headers['ETag'] }
      expect(response.status).to eq(304)
      expect(response.body).to be_empty
    end

    specify 'a variant revalidation is not modified' do
      url = "/api/v1/images/file/sha/#{sha}/thumb?project_token=#{project.api_access_token}"
      get url
      get url, headers: { 'If-None-Match' => response.headers['ETag'] }
      expect(response.status).to eq(304)
    end

    specify 'a revalidation after the project token changes is refused' do
      get original_url
      etag = response.headers['ETag']
      project.update_column(:api_access_token, 'a_new_token')
      get original_url, headers: { 'If-None-Match' => etag }
      expect([200, 304]).not_to include(response.status)
    end

    specify 'a revalidation after the image is destroyed is not found' do
      get original_url
      etag = response.headers['ETag']
      image.destroy!
      get original_url, headers: { 'If-None-Match' => etag }
      expect(response.status).to eq(404)
    end

    specify 'does not redirect to a storage url' do
      get original_url
      expect(response.location).to be_nil
    end

    # SVG can carry script, which would run on this site's origin if the file were opened directly
    context 'SVG' do
      let!(:svg) {
        path = File.join(Rails.configuration.x.test_tmp_file_dir, 'script.svg')
        File.write(path, '<svg xmlns="http://www.w3.org/2000/svg" width="400" height="200"><rect width="400" height="200"/><script>alert(1)</script></svg>')
        FactoryBot.create(:valid_image, project:, by: user, image_file: Rack::Test::UploadedFile.new(path, 'image/svg+xml'))
      }

      specify 'original is not served as an inline svg' do
        get "/api/v1/images/file/sha/#{svg.sha}?project_token=#{project.api_access_token}"
        expect(response.status).to eq(200)
        expect(response.media_type).not_to eq('image/svg+xml')
        expect(response.headers['Content-Disposition']).to start_with('attachment')
        expect(response.headers['X-Content-Type-Options']).to eq('nosniff')
      end

      specify 'variants are rasters, inline' do
        get "/api/v1/images/file/sha/#{svg.sha}/thumb?project_token=#{project.api_access_token}"
        expect(response.media_type).to eq('image/png')
        expect(response.headers['Content-Disposition']).to start_with('inline')
      end
    end
  end

  specify 'api sha without token is refused' do
    get "/api/v1/images/file/sha/#{sha}"
    expect(response.status).not_to eq(302)
  end

  specify 'api sha with another project token is not found' do
    other = FactoryBot.create(:valid_project, :project_valid_token, by: user)
    get "/api/v1/images/file/sha/#{sha}?project_token=#{other.api_access_token}"
    expect(response.status).to eq(404)
  end

  specify 'api sha unknown size is not routed' do
    get "/api/v1/images/file/sha/#{sha}/huge?project_token=#{project.api_access_token}"
    expect(response.status).to eq(404)
  end

  context 'when a variant can not be generated' do
    let(:missing_image_bytes) { File.binread(Rails.root.to_s + Image::MISSING_IMAGE_PATH) }

    # e.g. legacy data migrated as-is
    def replace_original_with(bytes)
      File.binwrite(ActiveStorage::Blob.service.path_for(image.image_file.key), bytes)
      image.image_file.blob.update_column(:checksum, Digest::MD5.base64digest(bytes))
    end

    specify 'an undecodable original gets the missing image' do
      replace_original_with('not an image')
      get "/api/v1/images/file/sha/#{Image.checksum_to_sha(Digest::MD5.base64digest('not an image'))}/thumb?project_token=#{project.api_access_token}"
      expect(response.status).to eq(422)
      expect(response.body.b).to eq(missing_image_bytes)
    end

    specify 'an original altered in storage gets the missing image' do
      File.binwrite(ActiveStorage::Blob.service.path_for(image.image_file.key), 'not an image')
      get "/api/v1/images/file/sha/#{sha}/thumb?project_token=#{project.api_access_token}"
      expect(response.status).to eq(422)
      expect(response.body.b).to eq(missing_image_bytes)
    end

    specify 'a content type without variant support gets the missing image' do
      image.image_file.blob.update_column(:content_type, 'image/x-xcf')
      get "/api/v1/images/file/sha/#{sha}/medium?project_token=#{project.api_access_token}"
      expect(response.status).to eq(422)
      expect(response.body.b).to eq(missing_image_bytes)
    end

    specify 'the original is still served' do
      replace_original_with('not an image')
      get "/api/v1/images/file/sha/#{Image.checksum_to_sha(Digest::MD5.base64digest('not an image'))}?project_token=#{project.api_access_token}"
      expect(response.status).to eq(200)
    end

    specify 'the missing image is not cached' do
      replace_original_with('not an image')
      get "/api/v1/images/file/sha/#{Image.checksum_to_sha(Digest::MD5.base64digest('not an image'))}/thumb?project_token=#{project.api_access_token}"
      expect(response.headers['Cache-Control'].to_s).not_to include('public')
      expect(response.headers['Cache-Control'].to_s).not_to include('immutable')
    end
  end

  # Image files are only reachable by session, project token (served directly), or a storage url
  # that expires (session); never by a permanent, unchecked (signed id) Active Storage url.
  context 'no permanent unchecked links' do
    include ActiveSupport::Testing::TimeHelpers

    let(:signed_id_route) { %r{/rails/active_storage/(blobs|representations)/} }

    def after_expiry(&block)
      travel(ActiveStorage.service_urls_expire_in + 1.minute, &block)
    end

    def short_url_target(short_url)
      Shortener::ShortenedUrl.find_by(unique_key: short_url.split('/s/').last).url
    end

    specify 'api sha files never hand out a storage url' do
      ['', '/thumb', '/medium'].each do |size|
        get "/api/v1/images/file/sha/#{sha}#{size}?project_token=#{project.api_access_token}"
        expect(response.location).to be_nil, size
        expect(response.body.b).not_to include('/rails/active_storage/'), size
      end
    end

    specify 'api responses have no signed id links, and short links carry the project token' do
      otu = FactoryBot.create(:valid_otu, project:, by: user)
      Depiction.create!(depiction_object: otu, image:, project:, by: user)

      short_urls = []
      [
        '/api/v1/images', "/api/v1/images/#{image.id}", "/api/v1/images/sha/#{sha}",
        "/api/v1/otus/#{otu.id}/inventory/images", "/api/v1/images/#{otu.id}/inventory"
      ].each do |path|
        get "#{path}?project_token=#{project.api_access_token}"
        expect(response.status).to eq(200), path
        expect(response.body).not_to match(signed_id_route), path
        short_urls += response.body.scan(%r{https?://[^"]+/s/\w+})
      end

      expect(short_urls).not_to be_empty
      short_urls.uniq.each do |s|
        expect(short_url_target(s)).to include("project_token=#{project.api_access_token}")
      end
      expect(Shortener::ShortenedUrl.pluck(:url).grep(signed_id_route)).to eq([])
    end

    context 'session' do
      # A real sign in, pages render the full layout
      before do
        post '/sessions', params: { session: { email: user.email, password: Rails.configuration.x.test_user_password } }
        get "/projects/#{project.id}/select"
      end

      specify 'file storage url expires' do
        get "/images/#{image.id}/file/medium"
        location = response.location
        expect(follow(location).status).to eq(200)
        after_expiry { expect(follow(location).status).to eq(404) }
      end

      specify 'an svg original is not served inline' do
        path = File.join(Rails.configuration.x.test_tmp_file_dir, 'session.svg')
        File.write(path, '<svg xmlns="http://www.w3.org/2000/svg" width="400" height="200"><script>alert(1)</script></svg>')
        svg = FactoryBot.create(:valid_image, project:, by: user, image_file: Rack::Test::UploadedFile.new(path, 'image/svg+xml'))
        get "/images/#{svg.id}/file"
        storage = follow(response.location)
        expect(storage.media_type).not_to eq('image/svg+xml')
        expect(storage.headers['Content-Disposition']).to start_with('attachment')
      end

      specify 'responses have no signed id links' do
        ["/images/#{image.id}.json", "/images/#{image.id}"].each do |path|
          get path
          expect(response.status).to eq(200), path
          expect(response.body).not_to match(signed_id_route), path
        end
        expect(Shortener::ShortenedUrl.pluck(:url).grep(signed_id_route)).to eq([])
      end
    end
  end

  specify 'api sha show still works' do
    get "/api/v1/images/sha/#{sha}?project_token=#{project.api_access_token}"
    expect(response.status).to eq(200)
  end

  specify 'api show by sha still works' do
    get "/api/v1/images/#{sha}?project_token=#{project.api_access_token}"
    expect(response.status).to eq(200)
  end

  specify 'api scale_to_box by sha still works' do
    get "/api/v1/images/file/sha/#{sha}/scale_to_box/0/0/10/10/5/5?project_token=#{project.api_access_token}"
    expect(response.status).to eq(200)
    expect(response.body.bytesize).to be > 0
  end

  context 'session' do
    before do
      allow_any_instance_of(ApplicationController).to receive(:sessions_current_user).and_return(user)
      allow_any_instance_of(ApplicationController).to receive(:sessions_current_user_id).and_return(user.id)
      allow_any_instance_of(ApplicationController).to receive(:sessions_current_project_id).and_return(project.id)
      allow_any_instance_of(ApplicationController).to receive(:sessions_signed_in?).and_return(true)
    end

    specify 'file redirects to the original' do
      get "/images/#{image.id}/file"
      expect(response.status).to eq(302)
      expect(follow(response.location).body.b).to eq(original_bytes)
    end

    specify 'file/thumb redirects to a variant' do
      get "/images/#{image.id}/file/thumb"
      expect(response.status).to eq(302)
      expect(follow(response.location).status).to eq(200)
    end
  end

  specify 'file without a session is not served' do
    get "/images/#{image.id}/file"
    expect(response.location.to_s).not_to include('active_storage')
  end
end
