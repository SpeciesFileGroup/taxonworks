class DownloadsController < ApplicationController
  include DataControllerConfiguration::ProjectDataControllerConfiguration

  before_action :set_download, only: [:show, :download_file, :destroy, :update, :file, :edit]
  before_action :set_download_api, only: [:api_file, :api_show, :api_destroy]

  after_action -> { set_pagination_headers(:downloads) }, only: [:api_index], if: :json_request?

  skip_forgery_protection only: [:api_build, :api_destroy]

  # GET /downloads
  # GET /downloads.json
  def index
    respond_to do |format|
      format.html do
        @recent_objects = Download.unscoped.recent_from_project_id(sessions_current_project_id).order(updated_at: :desc).limit(10)
        render '/shared/data/all/index'
      end
      format.json {
        @downloads = Queries::Download::Filter.new(params)
          .all
          .page(params[:page])
          .per(params[:per])
      }
    end
  end

  # GET /downloads/1
  def show
  end

  # GET /downloads/1/edit
  def edit
  end

  # DELETE /downloads/1
  # DELETE /downloads/1.json
  def destroy
    @download.destroy
    respond_to do |format|
      if @download.destroyed?
        format.html { destroy_redirect @download, notice: 'Download was successfully destroyed.' }
        format.json { head :no_content}
      else
        format.html { destroy_redirect @download, notice: 'Download was not destroyed, ' + @download.errors.full_messages.join('; ') }
        format.json { render json: @download.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH /downloads/1
  # PATCH /downloads/1.json
  def update
    respond_to do |format|
      if @download.update(download_params)
        format.html { redirect_to @download.metamorphosize, notice: 'Download was successfully updated.' }
        format.json { render :show, location: @download.metamorphosize }
      else
        format.html { render action: 'edit' }
        format.json { render json: @download.errors, status: :unprocessable_content }
      end
    end
  end

  # GET /downloads/list
  # GET /downloads/list.json
  def list
    # has a default scope
    @downloads = Download.unscoped.where(project_id: sessions_current_project_id).order(:id).page(params[:page]).per(params[:per])
  end

  # GET /downloads/1/file
  def file
    if @download.ready?
      send_download(@download)
    else
      redirect_to download_url
    end
  end

  def api_index
    # If default scope is removed return here
    @downloads = Download.where(project_id: sessions_current_project_id)
      .order('downloads.id').page(params[:page]).per(params[:per])
    render '/downloads/api/v1/index'
  end

  # GET /api/v1/downloads/123/file.json
  def api_file
    if @download.ready?
      send_download(@download)
    else
      render json: { success: false }
    end
  end

  def api_show
    render '/downloads/api/v1/show'
  end

  # GET /api/v1/downloads/dwc_archive_complete?project_token=<>
  def api_dwc_archive_complete
    project = Project.find(sessions_current_project_id)

    if !project.complete_dwc_download_is_public? || !project.api_access_token
      render json: { success: false }, status: :forbidden
      return
    end

    begin
      if download = Download::DwcArchive::Complete.process_complete_download_request(project)
        send_download(download)
        return
      end
    rescue TaxonWorks::Error => e
      render json: { status: e.to_s }, status: :unprocessable_content
      return
    end

    # Complete project download doesn't exist yet, spin one up.
    # *All* options for complete downloads are determined from project
    # preferences, not from public request via api.
    # !! Publicly explodes if EML prefs contain 'STUB' text.
    # If no user token or user session then create as the complete download
    # user.
    by_id = Current.user_id || project.complete_dwc_download_default_user_id
    Download::DwcArchive::Complete.create!(by: by_id, project:)
    render json: { status: 'A download is being created' }, status: :unprocessable_content
  end

  private

  def send_download(download)
    path = download.file_path
    size = path.size
    etag = %("#{download.sha2}") if download.sha2.present?
    response.headers['Accept-Ranges'] = 'bytes'
    response.headers['ETag'] = etag if etag

    ranges = download_ranges(size, etag)
    if ranges == []
      response.headers['Content-Range'] = "bytes */#{size}"
      return head :range_not_satisfiable
    end

    range = ranges&.first
    download.increment!(:times_downloaded) if request.get? && (!range || range.begin.zero?)
    response.headers['Content-Length'] = (range ? range.size : size).to_s
    return send_file(path) unless range

    send_file_headers!(filename: path.basename.to_s)
    self.status = :partial_content
    response.headers['Content-Range'] = "bytes #{range.begin}-#{range.end}/#{size}"
    # BaseIterator streams only the requested bytes without exposing the full file via to_path.
    self.response_body = Rack::Files::BaseIterator.new(path, ranges, mime_type: content_type, size: size)
  end

  def download_ranges(size, etag)
    return unless request.get?

    validator = request.headers['If-Range']
    return if validator && validator != etag

    # Rack coerces non-numeric offsets to zero. Ignore malformed and multipart ranges.
    header = request.headers['Range']
    return unless header&.match?(/\Abytes=(?:\d+-\d*|-\d+)\z/i)

    Rack::Utils.get_byte_ranges(header.downcase, size)
  end

  def set_download
    # Why .unscoped ?
    @download = Download.unscoped.where(project_id: sessions_current_project_id).find(params[:id])
  end

  def set_download_api
    @download = Download.unscoped.where(is_public: true, project_id: sessions_current_project_id).find(params[:id])
  end

  def download_params
    params.require(:download).permit(:is_public, :name, :expires )
  end

end
