class TaxonDeterminationsController < ApplicationController
  include DataControllerConfiguration::ProjectDataControllerConfiguration

  before_action :set_taxon_determination, only: [:show, :edit, :update, :destroy, :api_show]
  after_action -> { set_pagination_headers(:taxon_determinations) }, only: [:index, :api_index], if: :json_request?

  # GET /taxon_determinations
  # GET /taxon_determinations.json
  def index
    respond_to do |format|
      format.html {
        @recent_objects = TaxonDetermination.recent_from_project_id(sessions_current_project_id).order(updated_at: :desc).limit(10)
        render '/shared/data/all/index'
      }
      format.json {
        @taxon_determinations = Queries::TaxonDetermination::Filter.new(params).all
        .order(:taxon_determination_object_type, :taxon_determination_object_id, :position)
        .page(params[:page])
        .per(params[:per])
      }
    end
  end

  # GET /api/v1/taxon_determinations
  def api_index
    q = ::Queries::TaxonDetermination::Filter.new(params.merge!(api: true)).all
      .where(project_id: sessions_current_project_id)
      .order('taxon_determinations.id')

    respond_to do |format|
      format.json {
        @taxon_determinations = q.page(params[:page]).per(params[:per])
        render '/taxon_determinations/api/v1/index'
      }
    end
  end

  # GET /api/v1/taxon_determinations/:id
  def api_show
    render '/taxon_determinations/api/v1/show'
  end

  def list
    @taxon_determinations = TaxonDetermination.with_project_id(sessions_current_project_id).order(:id).page(params[:page]) #.per(10) #.per(3)
  end

  # GET /taxon_determinations/1
  # GET /taxon_determinations/1.json
  def show
  end

  # GET /taxon_determinations/new
  def new
    @taxon_determination = TaxonDetermination.new
  end

  # GET /taxon_determinations/1/edit
  def edit
  end

  # POST /taxon_determinations
  # POST /taxon_determinations.json
  def create
    @taxon_determination = TaxonDetermination.new(taxon_determination_params)

    respond_to do |format|
      if @taxon_determination.save
        format.html { redirect_to @taxon_determination, notice: 'Taxon determination was successfully created.' }
        format.json { render action: 'show', status: :created, location: @taxon_determination }
      else
        format.html { render action: 'new' }
        format.json { render json: @taxon_determination.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /taxon_determinations/1
  # PATCH/PUT /taxon_determinations/1.json
  def update
    respond_to do |format|
      if @taxon_determination.update(taxon_determination_params)
        format.html { redirect_to @taxon_determination, notice: 'Taxon determination was successfully updated.' }
        format.json { render action: 'show', status: :created, location: @taxon_determination }
      else
        format.html { render action: 'edit' }
        format.json { render json: @taxon_determination.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /taxon_determinations/1
  # DELETE /taxon_determinations/1.json
  def destroy
    @taxon_determination.destroy
    respond_to do |format|
      if @taxon_determination.destroyed?
        format.html { destroy_redirect @taxon_determination, notice: 'Taxon determination was successfully destroyed.' }
        format.json { head :no_content }
      else
        format.html { destroy_redirect @taxon_determination, notice: 'Taxon determination was not destroyed, ' + @taxon_determination.errors.full_messages.join('; ') }
        format.json { render json: @taxon_determination.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH /taxon_determinations/reorder?id[]=1
  def reorder
    params[:id].reverse.each do |taxon_determination_id|
      TaxonDetermination.find(taxon_determination_id).move_to_top
    end
    render json: true
  end

  # GET /taxon_determinations/search
  def search
    if params[:id].blank?
      redirect_to taxon_determination_path, alert: 'You must select an item from the list with a click or tab press before clicking show.'
    else
      redirect_to taxon_determination_path(params[:id])
    end
  end

  def autocomplete
    @taxon_determinations = TaxonDetermination.find_for_autocomplete(params)
      .where(project_id: sessions_current_project_id)
      .limit(40)
      .distinct
    data = @taxon_determinations.collect do |t|
      {id: t.id,
       label: helpers.taxon_determination_tag(t),
       response_values: {
         params[:method] => t.id
       },
       label_html: helpers.taxon_determination_tag(t) 
      }
    end

    render json: data
  end

  # GET /taxon_determinations/download
  def download
    send_data Export::CSV.generate_csv(TaxonDetermination.where(project_id: sessions_current_project_id)),
      type: 'text',
      filename: "taxon_determinations_#{DateTime.now}.tsv"
  end

  # POST /taxon_determinations/batch_create
  #   collection_object_id[] or field_occurrence_id[]
  def batch_create
    field_occurrence_id = params[:field_occurrence_id]
    collection_object_id = params[:collection_object_id]

    if field_occurrence_id.present? == collection_object_id.present?
      render json: {
          error: 'Provide exactly one of collection_object_id or ' \
            'field_occurrence_id.'
        },
        status: :unprocessable_content
      return
    end

    object_id, object_type =
      if field_occurrence_id.present?
        [field_occurrence_id, 'FieldOccurrence']
      else
        [collection_object_id, 'CollectionObject']
      end

    render json: TaxonDetermination.batch_create(
      object_id,
      taxon_determination_params.to_h.merge(
        project_id: sessions_current_project_id,
        by: sessions_current_user_id
      ),
      object_type:
    )
  end

  private
  def set_taxon_determination
    @taxon_determination = TaxonDetermination.with_project_id(sessions_current_project_id).find(params[:id])
    @recent_object = @taxon_determination
  end

  def taxon_determination_params
    params.require(:taxon_determination).permit(
      :taxon_determination_object_id, :taxon_determination_object_type,
      :otu_id, :year_made, :month_made, :day_made, :position,
      roles_attributes: [:id, :_destroy, :type, :organization_id, :person_id, :position, person_attributes: [:last_name, :first_name, :suffix, :prefix]],
      otu_attributes: [:id, :_destroy, :name, :taxon_name_id]
    )
  end

end
