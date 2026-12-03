class SourcesController < ApplicationController
  include DataControllerConfiguration::SharedDataControllerConfiguration

  # Rows per `match` request, the Match sources task's (it sends larger
  # inputs in chunks). Not the API's: api_match takes a single citation.
  MATCH_ROWS_LIMIT = 500

  # Candidates returned by api_match, per citation.
  API_MATCH_CANDIDATES_LIMIT = 5

  # Citations api_match takes at once (`citations[]`). A GET's query string
  # is also capped, at 10 KB by Puma, which most often comes first.
  API_MATCH_CITATIONS_LIMIT = 100

  before_action :set_source, only: [:show, :edit, :update, :destroy, :clone, :api_show]
  after_action -> { set_pagination_headers(:sources) }, only: [:index, :api_index, :api_bibliography], if: :json_request?

  # GET /sources
  # GET /sources.json
  def index
    respond_to do |format|
      format.html do
        @recent_objects = Source.created_this_week.order(updated_at: :desc).limit(10)
        render '/shared/data/all/index'
      end
      format.json {
        @sources = Queries::Source::Filter.new(params).all
        .order(:cached)
        .page(params[:page])
        .per(params[:per])
      }
      format.bib {
        # TODO - handle count and download
        @sources = Queries::Source::Filter.new(params).all
        .order(:cached)
        .page(params[:page])
        .per(params[:per] || 2000)
      }
    end
  end

  def list
    @sources = Source.page(params[:page])
  end

  # GET /sources/1
  # GET /sources/1.json
  def show
  end

  # POST /sources/1/clone.json
  def clone
    respond_to do |format|

      # Don't panic, this `clone` is custom, see source.rb
      @source = @source.clone

      if @source.valid?

        @source.project_sources << ProjectSource.new(project_id: sessions_current_project_id)

        format.html { redirect_to edit_source_path(@source), notice: 'Clone successful, on new record.' }
        format.json { render :show }
      else
        format.html { redirect_to edit_source_path(@source), notice: 'Clone failed.  On original original.' }
        format.json { render json: @source.errors, status: :unprocessable_content }
      end
    end
  end

  # GET /sources/1/edit
  def edit
    redirect_to new_source_task_path(source_id: @source.id), notice: 'Editing in new interface.'
  end

  # GET /sources/new
  def new
    redirect_to new_source_task_path, notice: 'Redirected to new interface.'
  end

  # POST /sources
  # POST /sources.json
  def create
    params[:source].merge!( { project_sources_attributes: [{project_id: sessions_current_project_id}] } )
    @source = new_source

    respond_to do |format|
      begin
        if @source.errors.empty? && @source.save
          format.html { redirect_to url_for(@source.metamorphosize),
                        notice: "#{@source.type} successfully created." }
          format.json { render action: 'show', status: :created, location: @source.metamorphosize }
        else
          format.html { render action: 'new' }
          format.json { render json: @source.errors, status: :unprocessable_content }
        end
      rescue ActiveRecord::InvalidForeignKey => e
        serial = Serial.find_by(id: params.dig(:source, :serial_id))
        errors = serial.nil? ? ["Serial '#{params.dig(:source, :serial_id)}' not found."] : [e.to_s]

        format.html { render action: 'new' }
        format.json { render json: { errors: }, status: :unprocessable_content }
      end
    end
  end

  # GET /sources/select_options
  def select_options
    @sources = Source.select_optimized(sessions_current_user_id, sessions_current_project_id, params[:klass])
  end

  def attributes
    render json: ::Source.columns.select{
      |a| Queries::Source::Filter::ATTRIBUTES.include?(
        a.name.to_sym)
    }.collect{|b| {'name' => b.name, 'type' => b.type } }
  end

  # GET /sources/citation_object_types.json
  def citation_object_types
    render json: Source.joins(:citations)
      .where(citations: {project_id: sessions_current_project_id})
      .select('citations.project_id, citations.citation_object_type')
      .distinct
      .pluck(:citation_object_type).sort
  end

  # GET /sources/csl_types.json
  def csl_types
    render json: ::CSL_STYLES
  end

  def parse
    @source = new_source
    render '/sources/show'
  end

  # PATCH/PUT /sources/1
  # PATCH/PUT /sources/1.json
  def update
    respond_to do |format|
      if @source.update(source_params)
        # We go through this dance to handle changing types from verbatim to other
        @source = @source.becomes!(@source.type.safe_constantize)
        @source.reload # necessary to reload the cached value.
        format.html { redirect_to url_for(@source.metamorphosize), notice: 'Source was successfully updated.' }
        format.json { render :show, status: :ok, location: @source.metamorphosize }
      else
        format.html { render action: 'edit' }
        format.json { render json: @source.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /sources/1
  # DELETE /sources/1.json
  def destroy
    if @source.destroy
      respond_to do |format|
        format.html { redirect_to sources_url, notice: "Destroyed source #{@source.cached}" }
        format.json { head :no_content }
      end
    else
      respond_to do |format|
        format.html { render action: :show, notice: 'failed to destroy the source, there is likely data associated with it' }
        format.json { render json: @source.errors, status: :unprocessable_content }
      end
    end
  end

  def autocomplete
    @term = params.require(:term)
    @sources = Queries::Source::Autocomplete.new(
      @term,
      **autocomplete_params
    ).autocomplete
  end

  def search
    if params[:id].blank?
      redirect_to sources_path, notice: 'You must select an item from the list with a click or tab ' \
        'press before clicking show.'
    else
      redirect_to source_path(params[:id])
    end
  end

  # GET /sources/batch_load
  def batch_load
  end

  # PATCH /sources/batch_update.json?source_query=<>&serial_id
  def batch_update
    if r = Source::Bibtex.batch_update(
        preview: params[:preview],
        source: source_params.merge(by: sessions_current_user_id),
        source_query: params[:source_query],
        user_id: sessions_current_user_id,
        project_id: sessions_current_project_id
      )
      render json: r.to_json, status: :ok
    else
      render json: {}, status: :unprocessable_content
    end
  end

  def preview_bibtex_batch_load
    redirect_to batch_load_sources_path, notice: 'No file has been selected.' and return if params[:file].blank?
    file = params.require(:file)
    @namespace_id = params[:namespace_id].presence
    @namespace = Namespace.find_by(id: @namespace_id) if @namespace_id.present?
    file_ok, mimetype = Utilities::Files.recognized_batch_file_type?(file.tempfile)
    if !file_ok
      redirect_to batch_load_sources_path,
        notice: "File '#{file.original_filename}' is of type '#{mimetype}', and not processable as BibTex."
    else
      @sources, message = Source.batch_preview(file.tempfile, @namespace_id)
      if @sources.size > 0
        sha256 = Digest::SHA256.file(file.tempfile)
        cookies[:batch_sources_md5] = sha256.hexdigest
        cookies[:batch_sources_namespace_id] = @namespace_id if @namespace_id.present?
        render 'sources/batch_load/bibtex/bibtex_batch_preview'
      else
        redirect_to batch_load_sources_path,
          notice: "Error parsing BibTeX :#{message}."
      end
    end
  end

  def create_bibtex_batch_load
    file = params.require(:file)
    redirect_to batch_load_sources_path, notice: 'no file has been selected' and return if file.blank?
    sha256 = Digest::SHA256.file(file.tempfile)
    if cookies[:batch_sources_md5] == sha256.hexdigest
      namespace_id = cookies[:batch_sources_namespace_id].presence
      if result_hash = Source.batch_create(file.tempfile, sessions_current_project_id, namespace_id)
        # error in results?
        @count = result_hash[:count]
        @sources = result_hash[:records]
        cookies.delete(:batch_sources_namespace_id)
        flash[:notice] = "Successfully batch created #{@count} sources."
        render 'sources/batch_load/bibtex/bibtex_batch_create'
      else
        flash[:notice] = 'Failed to create sources.'
        redirect_to batch_load_sources_path
      end
    else
      flash[:notice] = 'Batch upload must be previewed before it can be created.'
      redirect_to batch_load_sources_path
    end
  end

  # GET /sources/download
  def download
    send_data Export::CSV.generate_csv(
      Source.joins(:project_sources)
      .where(project_sources: {project_id: sessions_current_project_id})
      .all),
    type: 'text', filename: "sources_#{DateTime.now}.tsv"
  end

  # GET /sources/generate.json?<filter params>
  def generate
    sources = Queries::Source::Filter.new(params).all.page(params[:page]).per(params[:per] || 2000)
    @download = ::Export::Bibtex.download(
      sources,
      request.url,
      (params[:is_public] == 'true' ? true : false),
      params[:style_id]
    )
    render '/downloads/show'
  end

  # GET /sources/generate.json?<filter params>
  def download_formatted
    params.require(:style_id)
    @sources = Queries::Source::Filter.new(params).all
      .order(:cached)

    f = render_to_string(:index, formats: [:bib])

    respond_to do |format|
      format.pdf do
        pdf = ::Prawn::Document.new
        pdf.text(f, inline_format: true) # Formats <i>

        send_data(pdf.render, filename: "tw_bibliography_#{DateTime.now}.pdf", type: 'application/pdf')
      end

      format.json do
        send_data(f, filename: "tw_bibliography_#{DateTime.now}.txt", type: 'text/plain')
      end
    end
  end

  # GET /api/v1/sources
  def api_index
    @sources = Queries::Source::Filter.new(params.merge!(api: true)).all
      .order('sources.cached')
      .page(params[:page]).per(params[:per])
    render '/sources/api/v1/index'
  end

  # GET /api/v1/sources/bibliography
  def api_bibliography
    @sources = Queries::Source::Filter.new(params.merge!(api: true)).all
      .order('sources.cached')
      .select(:id, :cached)
      .page(params[:page]).per(params[:per])
    render json: @sources
  end

  # POST /sources/match.json
  #   rows - [{authors:, year:, title:, journal:, volume:, pages:, doi:,
  #     verbatim:}, ...], at most MATCH_ROWS_LIMIT, each value at most
  #     Match::Source::InputRow::MAX_LENGTH characters
  #   limit_to_project - 'true' to only consider Sources in the project
  #   year_window - gather Sources up to this many years from a row's year
  #   restrict_to - only consider the Sources of this Source filter link
  #     (see Queries::Query::Filter.params_from_link), all of its results
  # Each row's candidates, best first, each with how its fields compare (see
  # Match::Source::Candidates). The Match sources task judges them under the
  # user's options in the browser, so that changing an option doesn't match
  # again.
  #
  # TODO: once the app has a bounded cache store (Solid Cache), cache each
  # chunk's Candidates output here and judge it with Match::Source::Evaluation
  # under the task's options, as the API does, re-judging the cached
  # candidates when they change; then the task's evaluate.js can go.
  def match
    rows = match_params[:rows] || []

    if rows.size > MATCH_ROWS_LIMIT
      render json: { error: "At most #{MATCH_ROWS_LIMIT} rows per request." },
        status: :unprocessable_content
      return
    end

    if rows.any? { |row| Match::Source::InputRow.too_long?(row.to_h) }
      render json: {
        error: "Row values are at most #{Match::Source::InputRow::MAX_LENGTH} characters."
      }, status: :unprocessable_content
      return
    end

    restrict_to = match_restrict_to
    return if performed?

    @result = Match::Source::Candidates.new(
      rows: rows.map(&:to_h),
      project_id: sessions_current_project_id,
      limit_to_project: match_params[:limit_to_project] == 'true',
      year_window: (match_params[:year_window] || 2).to_i.clamp(0, 5),
      restrict_to:
    ).call
  rescue ActiveRecord::QueryCanceled
    render_match_timeout
  end

  # GET /api/v1/sources/match
  #   citation - a citation string; the fields of `match` (authors, year,
  #     ...) may be given as well, or instead, and win over what's parsed
  #     out of the citation
  #   citations[] - instead of citation (and fields): up to
  #     API_MATCH_CITATIONS_LIMIT citation strings, matched at once
  #   limit_to_project - 'true' to only consider the project's Sources,
  #     requires a project_token
  # The match if there is one, and the best API_MATCH_CANDIDATES_LIMIT
  # candidates worth showing, each with how its fields compare; judged under
  # Match::Source::Options::API_PRESET (see Match::Source::Evaluation). With a
  # project_token, of several that pass the project's is the match, and
  # `in_project` is reported. For citations[], a list of these, in order,
  # each with its `index`.
  def api_match
    if (error = api_match_error)
      render json: { error: }, status: :unprocessable_content
      return
    end

    results = Match::Source::Candidates.new(
      rows: api_match_rows,
      project_id: sessions_current_project_id,
      limit_to_project: api_match_limit_to_project?
    ).call

    options = Match::Source::Options.api
    # [[Evaluation, the candidates listed], ...], one per row
    @results = results.map { |result|
      evaluation = Match::Source::Evaluation.new(result, options)
      [evaluation, evaluation.listed.first(API_MATCH_CANDIDATES_LIMIT)]
    }
    @several = api_match_several?
    @in_project = sessions_current_project_id.present?
    render '/sources/api/v1/match'
  rescue ActiveRecord::QueryCanceled
    render_match_timeout
  end

  # GET /api/v1/sources/:id
  def api_show
    render '/sources/api/v1/show'
  end

  private

  def new_source
    if params[:bibtex_input].blank?
      Source.new(source_params)
    else
      Source::Bibtex.new_from_bibtex_text(params[:bibtex_input], sessions_current_project_id)
    end
  end

  def match_params
    params.permit(
      :limit_to_project,
      :year_window,
      :restrict_to,
      rows: Match::Source::Candidates::INPUT_KEYS
    )
  end

  # @return [ActiveRecord::Relation, nil] the Sources match's `restrict_to`
  #   filter link selects, nil when there's no link; renders an error, and
  #   returns nil, when the link can't be used
  def match_restrict_to
    return nil if match_params[:restrict_to].blank?

    filter =
      begin
        Queries::Source::Filter.from_link(match_params[:restrict_to])
      rescue Rack::QueryParser::QueryLimitError,
        Rack::QueryParser::ParameterTypeError,
        Rack::QueryParser::InvalidParameterError => e
        render json: { error: "The restrict to link can't be read: #{e.message}" },
          status: :unprocessable_content
        return nil
      end

    if filter.nil?
      render json: {
        error: 'The restrict to link has no Source filter parameters.'
      }, status: :unprocessable_content
      return nil
    end

    filter.all
  end

  # @return [Array<Hash>] api_match's rows, as Match::Source::Candidates takes
  #   them: one per `citations[]` entry, else the one api_match_row
  def api_match_rows
    @api_match_rows ||=
      if api_match_several?
        params[:citations].map { |citation| { verbatim: citation } }
      else
        [api_match_row]
      end
  end

  def api_match_several?
    params.key?(:citations)
  end

  # @return [Hash] api_match's row from `citation` and fields, as
  #   Match::Source::Candidates takes it: the `citation` param is the row's
  #   `verbatim`
  def api_match_row
    @api_match_row ||= begin
      row = params.permit(
        *(Match::Source::Candidates::INPUT_KEYS - [:verbatim]), :citation
      ).to_h.symbolize_keys
      row[:verbatim] = row.delete(:citation)
      row
    end
  end

  def api_match_limit_to_project?
    params[:limit_to_project] == 'true'
  end

  # A gathering query ran past its statement_timeout (see
  # Match::Source::Gather::STATEMENT_TIMEOUT_MS).
  def render_match_timeout
    render json: { error: 'Matching took too long; try again, or with fewer rows.' },
      status: :service_unavailable
  end

  # @return [String, nil] why api_match's params can't be matched
  def api_match_error
    if api_match_limit_to_project? && sessions_current_project_id.nil?
      'limit_to_project requires a project_token.'
    elsif api_match_several? && !api_match_citation_list?
      'citations is a list of citation strings; send it as ' \
        'citations[]=...&citations[]=...'
    elsif api_match_several? && api_match_row.compact.any?
      'citations[] is used instead of citation and fields; send it without them.'
    elsif api_match_rows.size > API_MATCH_CITATIONS_LIMIT
      "At most #{API_MATCH_CITATIONS_LIMIT} citations per request."
    elsif api_match_rows.any? { |row| Match::Source::InputRow.too_long?(row) }
      "citation and fields are at most #{Match::Source::InputRow::MAX_LENGTH} characters."
    end
  end

  def api_match_citation_list?
    citations = params[:citations]
    citations.is_a?(Array) && citations.all?(String)
  end

  def autocomplete_params
    params.permit(:limit_to_project).merge(project_id: sessions_current_project_id).to_h.symbolize_keys
  end

  def set_source
    @source = Source.find(params[:id])
    @recent_object = @source
  end

  def batch_params
  end

  def source_params
    params.require(:source).permit(
      :serial_id, :address, :annote, :author, :booktitle, :chapter,
      :crossref, :edition, :editor, :howpublished, :institution,
      :journal, :key, :month, :note, :number, :organization, :pages,
      :publisher, :school, :series, :title, :type, :volume, :doi,
      :abstract, :copyright, :language, :stated_year, :verbatim,
      :bibtex_type, :day, :year, :isbn, :issn, :verbatim_contents,
      :verbatim_keywords, :language_id, :translator, :year_suffix, :url, :type, :style_id,
      :convert_to_bibtex,
      project_sources_attributes: [:project_id],
      roles_attributes: [
        :id,
        :_destroy,
        :type,
        :person_id,
        :position,
        person_attributes: [
          :last_name, :first_name, :suffix, :prefix
        ]
      ]
    )
  end
end
