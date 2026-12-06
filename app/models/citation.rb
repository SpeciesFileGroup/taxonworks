# A Citation is an assertion that the subject (i.e. citation object/record/data instance),
# or some attribute of it, was referenced or originated in a Source.
#
# @!attribute citation_object_type
#   @return [String]
#     Rails STI, the class of the object being cited
#
# @!attribute citation_object_id
#   @return [Integer]
#    Rails STI, the id of the object being cited
#
# @!attribute source_id
#   @return [Integer]
#   the source ID
#
# @!attribute project_id
#   @return [Integer]
#   the project ID
#
# @!attribute pages
#   @return [String, nil]
#     a specific location/localization for the data in the Source, if you lead with an integer separated by space or punctation that
#     integer will be returned as the "first" page and usable in direct linkouts to Documents if available
#
# @!attribute is_original
#   @return [Boolean]
#     is this the first citation in which the data were observed?
#
class Citation < ApplicationRecord

  # Citations do not have Confidence or DataAttribute.

  include Housekeeping
  include Shared::Notes
  include Shared::Tags
  include Shared::IsData
  include Shared::PolymorphicAnnotator
  include Shared::BiologicalAssociationIndexHooks
  include SoftValidation
  include Citation::Taxonomy

  attr_accessor :no_cached

  # unify's dedup logic resets is_original to false on a would-be duplicate
  # before comparing it to the surviving Citation via #identical; if
  # is_original weren't ignored here that reset would make the two look
  # different and the duplicate would never be matched.
  IGNORE_IDENTICAL = [:is_original].freeze

  polymorphic_annotates('citation_object')

  # belongs_to :source, inverse_of: :origin_citations
  belongs_to :source, inverse_of: :citations

  has_many :citation_topics, inverse_of: :citation, dependent: :destroy
  has_many :topics, through: :citation_topics, inverse_of: :citations
  has_many :documents, through: :source

  validates_presence_of :source

  validates_uniqueness_of :source_id, scope: [:citation_object_id, :citation_object_type, :pages]
  validates_uniqueness_of :is_original, scope: [:citation_object_type, :citation_object_id], message: 'can only be assigned once per object.', allow_nil: true, if: -> { is_original? }

  accepts_nested_attributes_for :citation_topics, allow_destroy: true, reject_if: :reject_citation_topics
  accepts_nested_attributes_for :topics, allow_destroy: true, reject_if: :reject_topic

  before_destroy :prevent_if_required

  after_create :add_source_to_project

  before_save {@old_is_original = is_original_was}
  before_save {@old_citation_object_id = citation_object_id_was}
  before_save {@old_source_id = source_id_was}

  # Cached values are set after commit, see app/models/ARCHITECTURE.md
  after_commit :update_related_cached_values, on: [:create, :update, :destroy], unless: -> { Shared::Taxonomy::Batch.defer(self) }
  after_commit :set_cached_names_for_taxon_names, on: [:create, :update, :destroy], unless: -> { no_cached || Shared::Taxonomy::Batch.defer(self) }

  soft_validate(:sv_page_range, set: :page_range)

  def self.batch_create(params)
    ids = params[:citation_object_id]
    params.delete(:citation_object_id)

    citations = []
    Citation.transaction do
      begin
        ids.each do |id|
          citations.push Citation.create!(
            params.merge(
              citation_object_id: id
            )
          )
        end
      rescue ActiveRecord::RecordInvalid
        return false
      end
    end
    citations
  end

  # TODO: deprecate
  # @return [Scope of matching sources]
  def self.find_for_autocomplete(params)
    term = params['term']
    ending = term + '%'
    wrapped = '%' + term + '%'
    joins(:source).where('sources.cached ILIKE ? OR sources.cached ILIKE ? OR citation_object_type LIKE ?', ending, wrapped, ending).with_project_id(params[:project_id])
  end

  # @return [Boolean]
  #   true if is_original is checked, false if nil/false
  def is_original?
    is_original ? true : false
  end

  # @return [Set<Integer>]
  #   the subset of `citation_object_ids` that already have a citation
  #   identical to the one described by `source_id`, `pages`, and
  #   `is_original` (nil and false are treated as equivalent).
  def self.duplicate_citation_object_ids(
    citation_object_type:, citation_object_ids:, source_id:, pages:, is_original:
  )
    return Set.new if citation_object_ids.empty?

    # Stored pages are never blank (nilify_blanks), so match '' as nil.
    where(citation_object_type:, citation_object_id: citation_object_ids, source_id:, pages: pages.presence)
      .where(is_original: is_original ? true : [false, nil])
      .distinct
      .pluck(:citation_object_id)
      .to_set
  end

  # @return [String, nil]
  #    the first integer in the string, as a string
  def first_page
    /(?<i>\d+)/ =~ pages
    i
  end

  # @return [Integer, nil]
  #    if a target document
  def target_document_page
    target_document.try(:pdf_page_for, first_page).try(:first)
  end

  # @return [Document, nil]
  def target_document
    documents.order('documentation.position').first
  end

  # @return [ActiveRecord::Relation]
  #   BiologicalAssociationIndex records for the association cited by this citation
  def biological_association_indices
    return BiologicalAssociationIndex.none unless citation_object_type == 'BiologicalAssociation'

    BiologicalAssociationIndex.where(biological_association_id: citation_object_id)
  end

  protected

  def add_source_to_project
    !!ProjectSource.find_or_create_by(project:, source:)
  end

  def reject_citation_topics(attributed)
    attributes['id'].blank? && attributed['topic_id'].blank? && attributed['topic'].blank? && attributed['topic_attributes'].blank?
  end

  def reject_topic(attributed)
    attributed['name'].blank? || attributed['definition'].blank?
  end

  # Refresh the author/year cached values of TaxonNames whose original
  # citation was added, removed (toggled or destroyed), moved, or re-sourced.
  def update_related_cached_values
    return true unless citation_object_type == 'TaxonName'

    ids = []

    if destroyed?
      ids.push(citation_object_id) if is_original?
    elsif is_original? || @old_is_original
      if is_original != @old_is_original || citation_object_id != @old_citation_object_id || source_id != @old_source_id
        ids.push(citation_object_id)
        ids.push(@old_citation_object_id) if @old_is_original && @old_citation_object_id && @old_citation_object_id != citation_object_id
      end
    end

    # Fresh instances, the citation_object may have memoized its (former) source
    TaxonName.where(id: ids.compact.uniq).each do |t|
      t.deferring_cached_writes do
        t.set_cached_nomenclature_date # author year can depend on the date
        t.set_cached_author_columns
      end
    end

    true
  end

  def prevent_if_required
    # Note this ignores nested _destroys; for rails reasons we do that on
    # the parent instead, where everything 'just works'.
    return if marked_for_destruction?
    return if citation_object && citation_object.respond_to?(:ignore_citation_restriction) && citation_object.ignore_citation_restriction

    # Allow the destroy if citation_object itself is already committed to
    # being destroyed by an enclosing Shared::Unify#unify call - it's not
    # losing its last citation, it's going away entirely, so the "must have
    # at least one citation" guard below is moot.
    return if citation_object && UnifyDestroyContext.objects_in_destroy&.include?(
      { id: citation_object.id, type: citation_object.class.base_class.name }
    )

    if citation_object.requires_citation? && citation_object.citations.count == 1
      errors.add(:base, 'at least one citation is required')
      throw(:abort)
    end
  end

  def set_cached_names_for_taxon_names
    if is_original != @old_is_original || citation_object_id != @old_citation_object_id || source_id != @old_source_id
      if citation_object_type == 'TaxonNameRelationship' && TAXON_NAME_RELATIONSHIP_NAMES_INVALID.include?(citation_object.try(:type_name))
        begin
          TaxonNameRelationship.transaction do
            t = citation_object.subject_taxon_name
            vn = t.get_valid_taxon_name

            # The synonymy of vn, and its Combinations, in memory (#5213)
            store = Shared::Taxonomy::Store.for_synonymy(vn, [t])
            vn = store.names[vn.id] if store
            writer = Shared::Taxonomy::BulkUpdate.new

            begin
              n = t.get_full_name

              writer.add(t,
                cached: n,
                cached_html: t.get_full_name_html(n),
                cached_valid_taxon_name_id: vn.id)

              # @proceps: This and below is not updating cached names.  Is this required because timing (new dates) may change synonymy?
              t.combination_list_self.each do |c|
                writer.add(c, cached_valid_taxon_name_id: vn.id)
              end

              vn.list_of_invalid_taxon_names.each do |s|
                writer.add(s, cached_valid_taxon_name_id: vn.id)
                s.combination_list_self.each do |c|
                  writer.add(c, cached_valid_taxon_name_id: vn.id)
                end
              end

              writer.flush
            ensure
              store&.release
            end
          end
        rescue ActiveRecord::RecordInvalid
          raise
        end
        false
      end
    end
  end

  def sv_page_range
    if pages.blank?
      soft_validations.add(:pages, 'Citation pages are not provided')
    elsif source.pages.present?
      matchdata1 = pages.match(/(\d+) ?[-–] ?(\d+)|(\d+)/)
      if matchdata1
        citMinP = matchdata1[1] ? matchdata1[1].to_i : matchdata1[3].to_i
        citMaxP = matchdata1[2] ? matchdata1[2].to_i : matchdata1[3].to_i
        matchdata = source.pages.match(/(\d+) ?[-–] ?(\d+)|(\d+)/)
        if citMinP && citMaxP && matchdata
          minP = matchdata[1] ? matchdata[1].to_i : matchdata[3].to_i
          maxP = matchdata[2] ? matchdata[2].to_i : matchdata[3].to_i
          minP = 1 if minP == maxP && %w{book booklet manual mastersthesis phdthesis techreport}.include?(source.bibtex_type)
          unless (maxP && minP && minP <= citMinP && maxP >= citMaxP)
            soft_validations.add(:pages, 'Citation is out of the source page range')
          end
        end
      end
    end
  end

end
