class PreparationTypesController < ApplicationController
  include DataControllerConfiguration::SharedDataControllerConfiguration

  before_action :set_preparation_type, only: [:show, :edit, :update, :destroy]

  # GET /preparation_types
  # GET /preparation_types.json
  def index
    respond_to do |format|
      @preparation_types = PreparationType.all
      format.html do
        @recent_objects = PreparationType.order(updated_at: :desc).limit(10)
        render '/shared/data/all/index'
      end
      format.json {}
    end
  end

  # GET api/v1/preparation_types.json
  def api_index
    respond_to do |format|
      @preparation_types = PreparationType.all
      format.html do
        @recent_objects =
        render '/shared/data/all/index'
      end
      format.json {}
    end
  end

  # GET /api/v1/preparation_types.csv
  # GET /api/v1/preparation_types
  def api_index
    @preparation_types = PreparationType.order(:name)
    respond_to do |format|
      format.json {
        render '/preparation_types/api/v1/index'
      }
      format.csv {
        send_data Export::CSV.generate_csv(
          @preparation_types,
          exclude_columns: %w{updated_by_id created_by_id project_id},
        ), type: 'text', filename: "otus_#{DateTime.now}.tsv"
      }
    end
  end


  # GET /preparation_types/1
  # GET /preparation_types/1.json
  def show
  end

  # GET /preparation_types/new
  def new
    @preparation_type = PreparationType.new
  end

  # GET /preparation_types/1/edit
  def edit
  end

  # POST /preparation_types
  # POST /preparation_types.json
  def create
    @preparation_type = PreparationType.new(preparation_type_params)

    respond_to do |format|
      if @preparation_type.save
        format.html { redirect_to @preparation_type, notice: "Preparation type '#{@preparation_type.name}' was successfully created." }
        format.json { render action: 'show', status: :created, location: @preparation_type }
      else
        format.html { render action: 'new' }
        format.json { render json: @preparation_type.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /preparation_types/1
  # PATCH/PUT /preparation_types/1.json
  def update
    respond_to do |format|
      if @preparation_type.update(preparation_type_params)
        format.html { redirect_to @preparation_type, notice: 'Preparation type was successfully updated.' }
        format.json { head :no_content }
      else
        format.html { render action: 'edit' }
        format.json { render json: @preparation_type.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /preparation_types/1
  # DELETE /preparation_types/1.json
  def destroy
    @preparation_type.destroy
    respond_to do |format|
      format.html { redirect_to preparation_types_url }
      format.json { head :no_content }
    end
  end

  def list
    @preparation_types = PreparationType.order(:id).page(params[:page]) #.per(10) #.per(3)
  end

  def search
    if params[:id].blank?
      redirect_to preparation_type_path, alert: 'You must select an item from the list with a click or tab press before clicking show.'
    else
      redirect_to preparation_type_path(params[:id])
    end
  end

  def autocomplete
    @preparation_types = ::Queries::PreparationType::Autocomplete.new(
      params.require(:term)
    ).autocomplete
  end

  # GET /preparation_types/select_options?target=CollectionObject
  def select_options
    @preparation_types = PreparationType.select_optimized(
      sessions_current_user_id,
      sessions_current_project_id,
      params.require(:target)
    )
  end

  # GET /preparation_types/download
  def download
    send_data(Export::CSV.generate_csv(PreparationType.all),
              type: 'text',
              filename: "preparation_types_#{DateTime.now}.tsv")
  end

  # def autocomplete
  #   @preparation_types = PreparationType.find_for_autocomplete(params)
  #
  #   data = @preparation_types.collect do |t|
  #     {id: t.id,
  #      label: ApplicationController.helpers.preparation_type_tag(t),
  #      response_values: {
  #          params[:method] => t.id
  #      },
  #      label_html: ApplicationController.helpers.preparation_type_tag(t)
  #     }
  #   end
  #
  #   render :json => data
  # end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_preparation_type
    @preparation_type = PreparationType.find(params[:id])
    @recent_object = @preparation_type
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def preparation_type_params
    params.require(:preparation_type).permit(:name, :definition)
  end
end
