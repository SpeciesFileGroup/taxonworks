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

  # See .for_synonymy
  SYNONYMY_MINIMUM = 4

  # @return [Hash] {id => TaxonName}
  attr_reader :names

  # @param taxon_names [Array] of TaxonName instances, these become complete
  # @param registered [Array] of TaxonName instances to use (rather than load)
  #   when they are reached, but that are not complete, e.g. the name whose
  #   change started a cascade
  # @param complete_combination_protonyms [Boolean] when true the Protonyms of
  #   complete Combinations are also complete (Combination names are built from them)
  # @param descendants [Boolean] when false descendants are not loaded (they
  #   may be the whole subtree), and getters needing them use the database
  def initialize(taxon_names, registered: [], complete_combination_protonyms: false, descendants: true)
    @descendants_loaded = descendants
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
    @relationship_citation_dates = {}
    @memo = {}

    taxon_names.each do |n|
      next unless n&.persisted?
      register(n)
      @complete << n.id
    end

    registered.each { |n| register(n) if n&.persisted? }

    complete_protonyms_of_combinations if complete_combination_protonyms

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

  # @return [Boolean]
  def descendants_loaded?
    @descendants_loaded
  end

  # @return [Array, nil] TaxonNames, excluding self, in no particular order,
  #   nil when descendants are not loaded
  def descendants(id)
    return nil unless @descendants_loaded
    @descendants[id]
  end

  # In-memory equivalent of the candidate filter in Protonym#list_of_coordinated_names:
  #
  #   Protonym.ancestors_and_descendants_of(self).with_rank_class_including(search_rank)
  #     .where(name: search_name).not_self(self).that_is_valid
  #
  # @return [Array, nil] of TaxonName, unordered, nil when descendants are not loaded
  def coordinated_name_candidates(id, search_rank, search_name)
    return nil unless @descendants_loaded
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

  # In-memory equivalent of `relationships.order_by_youngest_source_first.first`
  # (MAX(sources.cached_nomenclature_date) DESC NULLS LAST).
  #
  # @param relationships [Array] of TaxonNameRelationship loaded by this store
  # @return [TaxonNameRelationship, nil, :ambiguous]
  #   :ambiguous when more than one relationship shares the first position, the
  #   database order between them is unspecified, callers must use the query
  def youngest_by_citation(relationships)
    return nil if relationships.empty?
    return relationships.first if relationships.size == 1

    dates = relationships.collect { |r| [relationship_citation_dates(r.id).first, r] }
    dated = dates.select(&:first)
    candidates = dated.empty? ? dates : dated.select { |d, _| d == dated.collect(&:first).max }

    candidates.size == 1 ? candidates.first.last : :ambiguous
  end

  # In-memory equivalent of `relationships.order_by_oldest_source_first`
  # (MIN(sources.cached_nomenclature_date) ASC NULLS LAST). Ties, whose
  # database order is unspecified, are ordered by id.
  # @return [Array]
  def sort_by_oldest_citation(relationships)
    relationships.sort_by do |r|
      d = relationship_citation_dates(r.id).last
      [d.nil? ? 1 : 0, d || Date.new(0), r.id]
    end
  end

  # Builds a store for re-computing the synonymy of a valid name: the valid
  # name, every name reached by following synonym relationships to it
  # (subjects of relationships whose object is in the set, transitively), the
  # given names, and the Combinations of all of these (with their Protonyms).
  #
  # @param valid_taxon_name [TaxonName] used as is (not reloaded)
  # @param taxon_names [Array] of TaxonName instances, used as is
  # @return [Shared::Taxonomy::Store, nil]
  #   nil when fewer than SYNONYMY_MINIMUM names are involved, loading a
  #   store then costs more queries than it saves
  def self.for_synonymy(valid_taxon_name, taxon_names = [])
    given = ([valid_taxon_name] + taxon_names).compact.select(&:persisted?).uniq(&:id)

    synonym_ids = Utilities::Network.new.traverse([valid_taxon_name.id]) do |frontier|
      ::TaxonNameRelationship
        .where(object_taxon_name_id: frontier, type: ::TAXON_NAME_RELATIONSHIP_NAMES_SYNONYM)
        .pluck(:object_taxon_name_id, :subject_taxon_name_id)
        .collect { |o, s| [o, s, :synonym] }
    end.visited

    protonym_ids = (synonym_ids.to_a + given.collect(&:id)).uniq

    combination_ids = ::TaxonNameRelationship
      .where(subject_taxon_name_id: protonym_ids)
      .where('taxon_name_relationships.type LIKE ?', 'TaxonNameRelationship::Combination%')
      .distinct
      .pluck(:object_taxon_name_id)

    return nil if (protonym_ids + combination_ids).uniq.size < SYNONYMY_MINIMUM

    others = ::TaxonName.where(id: (protonym_ids + combination_ids) - given.collect(&:id)).to_a

    new(given + others, complete_combination_protonyms: true)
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

    @complete.each do |id|
      n = @names[id]
      # In place of the reload database getters do (e.g. #first_possible_valid_taxon_name_relationship),
      # so callers holding the instance see current relationships
      n.association(:taxon_name_relationships).reset
      n.association(:source).reset
      n.association(:valid_taxon_name).reset
      next unless n.is_a?(::Combination)
      ::Combination::APPLICABLE_RANKS.each_key { |rank| n.association(rank.to_sym).reset }
    end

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

  def complete_protonyms_of_combinations
    combination_ids = @complete.select { |id| @names[id].is_a?(::Combination) }
    return if combination_ids.empty?

    ids = ::TaxonNameRelationship
      .where(object_taxon_name_id: combination_ids, type: ::Combination::APPLICABLE_RANK_CLASSES)
      .distinct
      .pluck(:subject_taxon_name_id)

    register_ids(ids)
    ids.each { |id| @complete << id if @names[id] }
  end

  # @return [Array] [max, min] of sources.cached_nomenclature_date over the relationship's citations
  def relationship_citation_dates(id)
    @relationship_citation_dates[id] || [nil, nil]
  end

  def register_ids(ids)
    missing = ids.uniq - @names.keys
    return if missing.empty?
    ::TaxonName.where(id: missing).each { |n| register(n) }
  end

  def load_data
    ids = @complete.to_a

    load_ancestors(ids)
    load_descendants(ids) if @descendants_loaded
    load_relationships(ids)
    load_classifications(ids)
    load_original_sources(ids)
    load_author_last_names(ids)
    load_valid_taxon_names(ids)
  end

  # Preload belongs_to :valid_taxon_name. If cached_valid_taxon_name_id later
  # changes in memory the association detects the stale target and reloads.
  def load_valid_taxon_names(ids)
    register_ids(ids.collect { |id| @names[id].cached_valid_taxon_name_id }.compact)
    ids.each do |id|
      n = @names[id]
      next if n.cached_valid_taxon_name_id.nil?
      n.association(:valid_taxon_name).target = @names[n.cached_valid_taxon_name_id]
    end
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

    load_relationship_citation_dates(relationships.collect(&:id))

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

    # Preload has_one :<rank> associations of Combinations (unique per object and type)
    ids.each do |id|
      n = @names[id]
      next unless n.is_a?(::Combination)

      @relationships_as_object[id].each do |r|
        next unless (rank = ::Combination::INVERTED_RANKS[r.type])
        n.association(rank.to_sym).target = r.subject_taxon_name
      end

      ::Combination::APPLICABLE_RANKS.each_key do |rank|
        a = n.association(rank.to_sym)
        a.target = nil unless a.loaded?
      end
    end
  end

  def load_relationship_citation_dates(relationship_ids)
    return if relationship_ids.empty?

    ::Citation
      .joins(:source)
      .where(citation_object_type: 'TaxonNameRelationship', citation_object_id: relationship_ids)
      .group(:citation_object_id)
      .pluck(:citation_object_id, Arel.sql('MAX(sources.cached_nomenclature_date)'), Arel.sql('MIN(sources.cached_nomenclature_date)'))
      .each { |id, max, min| @relationship_citation_dates[id] = [max, min] }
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
