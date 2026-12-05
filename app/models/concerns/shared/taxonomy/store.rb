# An in-memory store (identity map) of TaxonNames and the data their cached
# values are built from, loaded in a fixed number of queries (#5213).
#
# Names passed to the store are "complete": their TaxonNameRelationships (as
# subject or object), TaxonNameClassifications, ancestors, and original
# citation dates are all loaded. Names reached through those (ancestors,
# the other end of relationships) are registered so that the same instance is
# always returned, but they are not complete; getters on them fall back to
# the database.
#
# Getters consult the store through TaxonName#taxonomy_store (see
# TaxonName::Taxonomy), and must return exactly what their database
# equivalent would.
#
# !! The store is only valid while the data it holds (other than the cached_*
# !! values of its own names, which are written through its instances) is
# !! unchanged. Use it for the length of one cascade step, then #release it.
#
# Claude authored the majority of this class (#5213).
#
class Shared::Taxonomy::Store

  # @return [Hash] {id => TaxonName}
  attr_reader :names

  # @param taxon_names [Array] of TaxonName instances, these become complete
  # @param registered [Array] of TaxonName instances to use (rather than load)
  #   when they are reached, but that are not complete, e.g. the name whose
  #   change started a cascade
  def initialize(taxon_names, registered: [])
    @names = {}
    @complete = Set.new
    @self_and_ancestors = {}
    @descendants = Hash.new { |h, k| h[k] = [] }
    @relationships_as_subject = Hash.new { |h, k| h[k] = [] }
    @relationships_as_object = Hash.new { |h, k| h[k] = [] }
    @classification_types = Hash.new { |h, k| h[k] = [] }
    @original_source_nomenclature_date = {}
    @original_source = {}
    @author_last_names = Hash.new { |h, k| h[k] = [] }
    @memo = {}

    taxon_names.each do |n|
      next unless n&.persisted?
      register(n)
      @complete << n.id
    end

    registered.each { |n| register(n) if n&.persisted? }

    load_data unless @complete.empty?
  end

  # @return [Boolean]
  def complete?(id)
    @complete.include?(id)
  end

  # @return [Array] TaxonNames, self first, in no particular order thereafter.
  #   Empty when there are no hierarchy rows, as the database would return.
  def self_and_ancestors(id)
    @self_and_ancestors[id] || []
  end

  # @return [Array] TaxonNames, excluding self, in no particular order
  def descendants(id)
    @descendants[id]
  end

  # In-memory equivalent of the candidate filter in Protonym#list_of_coordinated_names:
  #
  #   Protonym.ancestors_and_descendants_of(self).with_rank_class_including(search_rank)
  #     .where(name: search_name).not_self(self).that_is_valid
  #
  # @return [Array] of TaxonName, unordered
  def coordinated_name_candidates(id, search_rank, search_name)
    names = Array(search_name)
    (self_and_ancestors(id) + descendants(id)).select do |n|
      n.id != id &&
        n.cached_is_valid == true &&
        names.include?(n.name) &&
        n.rank_string.to_s.include?(search_rank.to_s)
    end
  end

  # @return [Array] TaxonNameRelationships, ordered by id
  def relationships_as_subject(id)
    @relationships_as_subject[id]
  end

  # @return [Array] TaxonNameRelationships, ordered by id
  def relationships_as_object(id)
    @relationships_as_object[id]
  end

  # @return [Array] of String, TaxonNameClassification types, ordered by id
  def classification_types(id)
    @classification_types[id]
  end

  # @return [Date, nil]
  def original_source_nomenclature_date(id)
    @original_source_nomenclature_date[id]
  end

  # @return [Array] of String (or nil), TaxonNameAuthor last names ordered by position
  def author_last_names(id)
    @author_last_names[id]
  end

  # Memoize a value for a registered name for the life of the store.
  # !! Only for values derived from data the store treats as unchanging.
  def memo(id, key)
    k = [id, key]
    return @memo[k] if @memo.key?(k)
    @memo[k] = yield
  end

  # Detach the store from its instances, restoring lazy loading of the
  # associations it preloaded.
  def release
    @complete.each do |id|
      n = @names[id]
      next unless n.is_a?(::Protonym)
      ::ORIGINAL_COMBINATION_RANKS.each_key { |rank| n.association(:"original_#{rank}").reset }
    end

    @complete.each { |id| @names[id].association(:source).reset }

    names.each_value { |n| n.taxonomy_store = nil if n.taxonomy_store.equal?(self) }
    @names = {}
    @complete = Set.new
    @memo = {}
  end

  private

  # @return [TaxonName] the registered instance
  def register(taxon_name)
    @names[taxon_name.id] ||= taxon_name
    @names[taxon_name.id].taxonomy_store = self
    @names[taxon_name.id]
  end

  def register_ids(ids)
    missing = ids.uniq - @names.keys
    return if missing.empty?
    ::TaxonName.where(id: missing).each { |n| register(n) }
  end

  def load_data
    ids = @complete.to_a

    load_ancestors(ids)
    load_descendants(ids)
    load_relationships(ids)
    load_classifications(ids)
    load_original_sources(ids)
    load_author_last_names(ids)
  end

  def load_ancestors(ids)
    rows = ::TaxonNameHierarchy.where(descendant_id: ids).pluck(:descendant_id, :ancestor_id)
    register_ids(rows.collect(&:last))

    rows.each do |descendant_id, ancestor_id|
      (@self_and_ancestors[descendant_id] ||= []) << @names[ancestor_id]
    end

    # Self first (generations 0), as consumers often expect it
    @self_and_ancestors.each do |id, a|
      a.delete(@names[id])
      a.unshift(@names[id])
    end
  end

  def load_descendants(ids)
    rows = ::TaxonNameHierarchy.where(ancestor_id: ids).where('generations > 0').pluck(:ancestor_id, :descendant_id)
    register_ids(rows.collect(&:last))
    rows.each { |ancestor_id, descendant_id| @descendants[ancestor_id] << @names[descendant_id] }
  end

  def load_relationships(ids)
    t = ::TaxonNameRelationship.arel_table

    relationships = ::TaxonNameRelationship
      .where(t[:subject_taxon_name_id].in(ids).or(t[:object_taxon_name_id].in(ids)))
      .order(:id)
      .to_a

    register_ids(relationships.flat_map { |r| [r.subject_taxon_name_id, r.object_taxon_name_id] })

    relationships.each do |r|
      r.association(:subject_taxon_name).target = @names[r.subject_taxon_name_id]
      r.association(:object_taxon_name).target = @names[r.object_taxon_name_id]

      @relationships_as_subject[r.subject_taxon_name_id] << r if complete?(r.subject_taxon_name_id)
      @relationships_as_object[r.object_taxon_name_id] << r if complete?(r.object_taxon_name_id)
    end

    # Preload has_one :original_<rank> associations (unique per object, see TaxonNameRelationship::OriginalCombination)
    ids.each do |id|
      n = @names[id]
      next unless n.is_a?(::Protonym)

      @relationships_as_object[id].each do |r|
        next unless r.type.start_with?('TaxonNameRelationship::OriginalCombination::')
        method = r.class.inverse_assignment_method
        n.association(method).target = r.subject_taxon_name if n.class.reflect_on_association(method)
      end

      ::ORIGINAL_COMBINATION_RANKS.each_key do |rank|
        a = n.association(:"original_#{rank}")
        a.target = nil unless a.loaded?
      end
    end
  end

  def load_classifications(ids)
    ::TaxonNameClassification
      .where(taxon_name_id: ids)
      .order(:id)
      .pluck(:taxon_name_id, :type)
      .each { |id, type| @classification_types[id] << type }
  end

  # Original citations are unique per object (see Citation), so the
  # has_one :source (through :origin_citation) association is preloaded.
  def load_original_sources(ids)
    rows = ::Citation
      .where(citation_object_type: 'TaxonName', citation_object_id: ids, is_original: true)
      .pluck(:citation_object_id, :source_id)

    sources = ::Source.where(id: rows.collect(&:last).uniq).index_by(&:id)

    rows.each do |id, source_id|
      next unless (s = sources[source_id])
      @original_source[id] = s
      @original_source_nomenclature_date[id] = s.cached_nomenclature_date
    end

    ids.each { |id| @names[id].association(:source).target = @original_source[id] }
  end

  def load_author_last_names(ids)
    ::TaxonNameAuthor
      .joins(:person)
      .where(role_object_type: 'TaxonName', role_object_id: ids)
      .order('roles.position ASC')
      .pluck(:role_object_id, 'people.last_name')
      .each { |id, last_name| @author_last_names[id] << last_name }
  end
end
