# The set of TaxonNames whose cached values *may* change when a
# set of seed TaxonNames change. An upper bound (D7a, #5213): computing it does
# not build any names.
#
# The network is "X influences Y" (directed), followed to a fixed point:
#
#   * :descendant - a genus- or species-group Protonym influences its descendants
#                   (cached, cached_html, secondary homonyms, author parentheses)
#   * :composes   - the subject of a combination-like relationship influences the object
#                   (OriginalCombination, Combination, CurrentCombination, OriginallyInvalid)
#   * :status     - the object of every other relationship influences the subject
#                   (synonymy/validity, misspelling, misapplication, classified as, ...)
#   * :valid      - a name influences names that reference it as cached_valid_taxon_name_id
#
# Traversal is level-synchronous breadth-first (see Utilities::Network), each
# level costs a fixed number of queries regardless of its width.
#
# Claude authored the majority of this class (#5213).
#
class Shared::Taxonomy::Scope

  # Upper bound on names visited, see D14 (#5213). Above this the scope
  # is reported as truncated and callers should batch.
  MAX_NODES = 50_000

  # TaxonNameRelationship types where the subject influences the object
  COMPOSING_RELATIONSHIP_PATTERNS = %w{
    TaxonNameRelationship::OriginalCombination::%
    TaxonNameRelationship::Combination::%
    TaxonNameRelationship::CurrentCombination
    %::OriginallyInvalid
  }.freeze

  # TaxonNameRelationship types where both directions are followed
  BIDIRECTIONAL_RELATIONSHIP_PATTERNS = %w{
    %::OriginallyInvalid
  }.freeze

  # @return [Utilities::Network::Traversal]
  attr_reader :traversal

  # @return [Utilities::Network]
  attr_reader :network

  # @param taxon_name_ids [Array, Set] the seeds
  # @param max_nodes [Integer, nil]
  def initialize(taxon_name_ids: [], max_nodes: MAX_NODES)
    @seed_ids = taxon_name_ids.to_a.compact.uniq
    @max_nodes = max_nodes
    @network = Utilities::Network.new
  end

  # @return [Shared::Taxonomy::Scope] a scope already resolved to the given ids
  def self.from_ids(ids)
    s = new(taxon_name_ids: ids, max_nodes: nil)
    s.instance_variable_set(:@taxon_name_ids, ids.to_set)
    s.instance_variable_set(:@truncated, false)
    s
  end

  # @return [Shared::Taxonomy::Scope] the union of scopes
  def self.union(*scopes)
    from_ids(scopes.flatten.inject(Set.new) { |s, o| s | o.taxon_name_ids })
  end

  # @return [Array]
  def seed_ids
    @seed_ids
  end

  # @return [Set] of TaxonName ids, includes the seeds
  def taxon_name_ids
    resolve unless @taxon_name_ids
    @taxon_name_ids
  end

  # @return [Boolean]
  def truncated?
    resolve unless @taxon_name_ids
    @truncated
  end

  # @return [Integer] the number of names that may change
  def to_i
    taxon_name_ids.size
  end

  alias_method :size, :to_i

  def empty?
    to_i == 0
  end

  # @return [Hash] {protonym: Integer, combination: Integer, total: Integer}
  def counts
    @counts ||= begin
      c = { protonym: 0, combination: 0 }
      taxon_name_ids.each_slice(10_000) do |ids|
        ::TaxonName.where(id: ids).group(:type).count.each do |type, n|
          case type
          when 'Protonym' then c[:protonym] += n
          when 'Combination' then c[:combination] += n
          else
            c[type.underscore.to_sym] = c.fetch(type.underscore.to_sym, 0) + n
          end
        end
      end
      c.merge(total: c.values.sum)
    end
  end

  def |(other)
    self.class.from_ids(taxon_name_ids | other.taxon_name_ids)
  end

  def &(other)
    self.class.from_ids(taxon_name_ids & other.taxon_name_ids)
  end

  def -(other)
    self.class.from_ids(taxon_name_ids - other.taxon_name_ids)
  end

  def include?(taxon_name_or_id)
    taxon_name_ids.include?(taxon_name_or_id.respond_to?(:id) ? taxon_name_or_id.id : taxon_name_or_id)
  end

  # @return [Array] the ids reached at each level, level 0 being the seeds
  def levels
    resolve unless @taxon_name_ids
    @traversal&.levels || [taxon_name_ids.to_a]
  end

  private

  def resolve
    @traversal = network.traverse(seed_ids, max_nodes: @max_nodes) { |frontier| edges_for(frontier) }
    @taxon_name_ids = @traversal.visited
    @truncated = @traversal.truncated?
  end

  # @return [Array] of [from, to, kind]
  def edges_for(frontier)
    edges = []
    frontier.each_slice(10_000) do |ids|
      edges.concat descendant_edges(ids)
      edges.concat composing_edges(ids)
      edges.concat status_edges(ids)
      edges.concat valid_edges(ids)
    end
    edges
  end

  def descendant_edges(ids)
    ::TaxonName
      .joins('JOIN taxon_name_hierarchies tnh ON tnh.descendant_id = taxon_names.id')
      .joins('JOIN taxon_names ancestor ON ancestor.id = tnh.ancestor_id')
      .where('tnh.generations > 0')
      .where(tnh: { ancestor_id: ids })
      .where(ancestor: { type: 'Protonym', rank_class: ::GENUS_AND_SPECIES_RANK_NAMES })
      .pluck('tnh.ancestor_id', 'taxon_names.id')
      .collect { |a, d| [a, d, :descendant] }
  end

  def composing_edges(ids)
    ::TaxonNameRelationship
      .where(subject_taxon_name_id: ids)
      .where(type_matches(COMPOSING_RELATIONSHIP_PATTERNS))
      .pluck(:subject_taxon_name_id, :object_taxon_name_id)
      .collect { |s, o| [s, o, :composes] }
  end

  def status_edges(ids)
    ::TaxonNameRelationship
      .where(object_taxon_name_id: ids)
      .where(type_matches(COMPOSING_RELATIONSHIP_PATTERNS).not.or(type_matches(BIDIRECTIONAL_RELATIONSHIP_PATTERNS)))
      .pluck(:object_taxon_name_id, :subject_taxon_name_id)
      .collect { |o, s| [o, s, :status] }
  end

  def valid_edges(ids)
    ::TaxonName
      .where(cached_valid_taxon_name_id: ids)
      .where.not(::TaxonName.arel_table[:id].eq(::TaxonName.arel_table[:cached_valid_taxon_name_id]))
      .pluck(:cached_valid_taxon_name_id, :id)
      .collect { |v, i| [v, i, :valid] }
  end

  def type_matches(patterns)
    t = ::TaxonNameRelationship.arel_table
    patterns.collect { |p| t[:type].matches(p) }.inject { |a, b| a.or(b) }
  end
end
