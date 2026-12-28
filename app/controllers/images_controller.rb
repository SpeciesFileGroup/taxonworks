require 'vips'

class ImagesController < ApplicationController
  include DataControllerConfiguration::ProjectDataControllerConfiguration
  include ActiveStorage::SetCurrent # Service URLs (e.g. Disk) are built from the request host

  # Raised when an original can't be made into a variant, e.g. an undecodable, missing, or altered file, or an unsupported type
  VARIANT_ERRORS = [
    ActiveStorage::InvariableError, ActiveStorage::FileNotFoundError, ActiveStorage::IntegrityError,
    ImageProcessing::Error, Vips::Error
  ].freeze
  after_action -> { set_pagination_headers(:images) }, only: [:index, :api_index, :api_image_inventory], if: :json_request?

  before_action :set_image, only: [:show, :edit, :update, :destroy, :file, :as_png, :api_as_png]

  # GET /images
  # GET /images.json
  def index
    respond_to do |format|
      format.html do
        @recent_objects = Image.recent_from_project_id(sessions_current_project_id).order(updated_at: :desc).limit(10)
        render '/shared/data/all/index'
      end
      format.json {
        @images = Queries::Image::Filter.new(params).all
          .where(project_id: sessions_current_project_id)
          .page(params[:page]).per(params[:per])
      }
    end
  end

  # GET /api/v1/otus/:id/inventory/images
  #  - routed here to take advantage of Pagination
  #  Fairly limited functionality now.
  def api_image_inventory
    @images = ::Queries::Image::Filter.new(
      params.permit(
        :otu_id,
        :otu_scope,
        otu_id: [],
        otu_scope: [])
    ).all.page(params[:page]).per(params[:per])
    render '/images/api/v1/index'
  end

  # GET /images/1
  # GET /images/1.json
  def show
  end

  # GET /api/v1/images
  def api_index
    @images = Queries::Image::Filter.new(params.merge!(api: true)).all
      .where(project_id: sessions_current_project_id)
      .page(params[:page]).per(params[:per])
    render '/images/api/v1/index'
  end

  # GET /api/v1/images/:id
  def api_show
    id = params[:id]
    if id =~ (/\A\d+\z/)
      @image = Image.where(project_id: sessions_current_project_id).find_by(id:)
    else
      @image = Image.where(project_id: sessions_current_project_id).with_sha(id).first
    end

    render plain: 'Not found. You may need to add a &project_token= param to the URL currently in your address bar to access these data. See https://api.taxonworks.org/ for more.', status: :not_found and return if @image.nil?

    render '/images/api/v1/show'
  end

  # GET /api/v1/images/file/sha/:sha(/:size)
  def api_image_file_sha
    @image = Image
      .where(project_id: sessions_current_project_id)
      .with_sha(params[:sha])
      .first

    if @image.present?
      send_image_file(@image, params[:size])
    else
      render plain: 'Image not found.', status: :not_found
    end
  end

  def api_image_show_sha
    @image = Image
      .where(project_id: sessions_current_project_id)
      .with_sha(params[:sha])
      .first

    if @image.present?
      render '/images/api/v1/show'
    else
      render plain: 'Image not found.', status: :not_found
    end
  end

  # GET /images/new
  def new
    @image = Image.new
  end

  # GET /images/1/edit
  def edit
  end

  # POST /images
  # POST /images.json
  def create
    @image = Image.deduplicate_create(image_params)
    respond_to do |format|
      if @image.persisted?
        format.html { redirect_to @image, notice: 'Identical image exists.' }
        format.json { render :show, status: :ok, location: @image }
      else
        if @image.save
          format.html { redirect_to @image, notice: 'Image was successfully created.' }
          format.json { render :show, status: :created, location: @image }
        else
          format.html { render :new }
          format.json { render json: @image.errors, status: :unprocessable_content }
        end
      end
    end
  end

  # PATCH/PUT /images/1
  # PATCH/PUT /images/1.json
  def update
    respond_to do |format|
      if @image.update(image_params)
        format.html { redirect_to @image, notice: 'Image was successfully updated.' }
        format.json { render :show, status: :ok, location: @image }
      else
        format.html { render :edit }
        format.json { render json: @image.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /images/1
  # DELETE /images/1.json
  def destroy
    if @image.destroy
      respond_to do |format|
        format.html { redirect_to images_url, notice: 'Image was successfully destroyed.' }
        format.json { head :no_content }
      end
    else
      respond_to do |format|
        format.html { redirect_to images_url, notice: @image.errors.full_messages.join('. ') }
        format.json { head :no_content, status: :im_used }
      end
    end
  end

  def list
    @images = Image.with_project_id(sessions_current_project_id).with_attached_image_file.order(:id).page(params[:page]) #.per(10) #.per(3)
  end

  # TODO: remove for /images.json
  def search
    if params[:id].blank?
      redirect_to images_path, alert: 'You must select an item from the list with a click or tab press before clicking show.'
    else
      redirect_to image_path(params[:id])
    end
  end

  def autocomplete
    @images = Queries::Image::Autocomplete.new(params[:term], project_id: sessions_current_project_id).autocomplete
  end

  # GET /images/download
  def download
    send_data(
      Export::CSV.generate_csv(Image.where(project_id: sessions_current_project_id)),
      type: 'text',
      filename: "images_#{DateTime.now}.tsv")
  end

  # GET /images/:id/extract/:x/:y/:height/:width
  def extract
    send_data Image.cropped_blob(params), type: 'image/jpg', disposition: 'inline'
  end

  # GET /images/:id/extract/:x/:y/:height/:width/:new_height/:new_width
  def scale
    send_data Image.resized_blob(params), type: 'image/jpg', disposition: 'inline'
  end

  # GET 'images/:id/scale_to_box/:x/:y/:width/:height/:box_width/:box_height'
  def scale_to_box
    send_data Image.scaled_to_box_blob(params), type: 'image/jpg', disposition: 'inline'
  end

  # GET 'api/v1/images/:id/scale_to_box/:x/:y/:width/:height/:box_width/:box_height'
  def api_scale_to_box
    send_data Image.scaled_to_box_blob(params), type: 'image/jpg', disposition: 'inline'
  end

  # GET 'api/v1/images/file/sha/:sha/scale_to_box/:x/:y/:width/:height/:box_width/:box_height'
  def api_scale_to_box_sha
    @image = Image
      .where(project_id: sessions_current_project_id)
      .with_sha(params[:sha])
      .first

    if @image.present?
      # Replace :sha with :id in params so scaled_to_box_blob works
      modified_params = params.merge(id: @image.id)
      send_data Image.scaled_to_box_blob(modified_params), type: 'image/jpg', disposition: 'inline'
    else
      render plain: 'Image not found.', status: :not_found
    end
  end

  # GET 'images/:id/as_png'
  def as_png
    send_data @image.original_as_png, type: 'image/png', disposition: 'inline'
  end

  # GET 'api/v1/images/:id/as_png'
  def api_as_png
    send_data @image.original_as_png, type: 'image/png', disposition: 'inline'
  end

  # GET /images/:id/ocr/:x/:y/:height/:width
  def ocr
    tempfile = Tempfile.new(['ocr', '.jpg'], tmp_image_directory, encoding: 'utf-8')
    tempfile.write(Image.cropped_blob(params).force_encoding('utf-8'))
    tempfile.rewind

    render json: {text: RTesseract.new(tempfile.path).to_s&.strip}
  end

  # GET /images/:id/file(/:size)
  def file
    redirect_to_image_file(@image, params[:size])
  end

  # GET /images/select_options?target=TaxonDetermination
  def select_options
    @images = Image.select_optimized(sessions_current_user_id, sessions_current_project_id, params.require(:target))
  end

  private

  def set_image
    @image = Image.with_project_id(sessions_current_project_id).find(params[:id])
    @recent_object = @image
  end

  def image_params
    params.require(:image).permit(
      :image_file,
      :pixels_to_centimeter,
      :filename_depicts_object,
      citations_attributes: [:id, :is_original, :_destroy, :source_id, :pages, :citation_object_id, :citation_object_type],
      sled_image_attributes: [:id, :_destroy, :metadata, :object_layout]
    )
  end

  # Callers must have authorized access to image.
  # Redirects to a short-lived storage service URL for the original, or a (lazily generated) variant.
  # @param size [String, nil] a variant name (thumb, medium), nil for the original
  def redirect_to_image_file(image, size)
    return if (file = image_file_or_variant(image, size)).nil?

    # Let browsers reuse the redirect, but not beyond the lifetime of the URL it points to.
    expires_in(ActiveStorage.service_urls_expire_in / 2, public: false)
    redirect_to file.url(disposition: :inline), allow_other_host: true
  end

  # Callers must have authorized access to image.
  # Sends the original, or a (lazily generated) variant, itself rather than redirecting to storage.
  # Caches (shared too) may store it, but must revalidate on every use, so that access is checked
  # each time, e.g. a changed project token or a removed image is no longer served.
  # A still valid revalidation is a (bodiless) 304.
  # @param size [String, nil] a variant name (thumb, medium), nil for the original
  def send_image_file(image, size)
    return if (file = image_file_or_variant(image, size)).nil?

    blob = size.present? ? file.image.blob : file.blob
    expires_now
    if stale?(etag: blob.checksum, public: true)
      # As Active Storage serves: types that could run script on this origin (e.g. SVG) are sent as a download
      options = { type: blob.content_type_for_serving, disposition: blob.forced_disposition_for_serving || 'inline', filename: blob.filename.to_s }

      if blob.service.respond_to?(:path_for) # Disk, no copy
        send_file(blob.service.path_for(blob.key), **options)
      else
        send_data(blob.download, **options)
      end
    end
  end

  # Renders a 404 (no file), or the missing image (variant can't be generated), when there's nothing to serve.
  # @return [ActiveStorage::Attached::One, ActiveStorage::VariantWithRecord, nil]
  def image_file_or_variant(image, size)
    if !image.image_file.attached?
      head :not_found
      return
    end

    size.present? ? image.image_file.variant(size.to_sym).processed : image.image_file
  rescue *VARIANT_ERRORS => e
    # Not cached, so a fixed original is picked up on the next request.
    logger.warn("Image #{image.id}: #{size} variant failed, #{e.class}: #{e.message}")
    send_file(Rails.root.to_s + Image::MISSING_IMAGE_PATH, type: 'image/jpeg', disposition: 'inline', status: :unprocessable_content)
    nil
  end

  def tmp_image_directory()
    tmp_dir = Rails.root.join('tmp', 'images')
    FileUtils.mkdir_p(tmp_dir)

    tmp_dir
  end
end
