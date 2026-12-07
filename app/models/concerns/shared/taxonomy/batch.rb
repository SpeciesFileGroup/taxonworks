# Defer TaxonName cached-value cascades for the length of a block, then
# rebuild every name in the combined scope once (D11, #5213).
#
#   Shared::Taxonomy::Batch.run do
#     # create/update/destroy TaxonNames, TaxonNameRelationships,
#     # TaxonNameClassifications, Citations, Roles, Sources, People ...
#   end
#
# Inside the block triggering classes record their seeds (see
# Shared::Taxonomy#taxonomy_seed_taxon_name_ids) rather than cascading.
# When the block exits normally the scope of all seeds is rebuilt with
# Shared::Taxonomy::Rebuild. If the block raises, nothing is rebuilt.
#
# With `async: true` the rebuild is enqueued (TaxonomyRebuildJob) instead,
# intended for script-based batch loads (D4).
#
# Nested blocks join the outermost. State is per thread.
#
# Relationship to the older flags:
#   * `no_cached` (TaxonName, TaxonNameRelationship, Citation, Person) and
#     `TaxonName.no_cached_thread` skip cached values entirely, nothing is rebuilt.
#   * Batch defers and then rebuilds; prefer it for loads.
#
# Claude authored the majority of this class (#5213).
#
class Shared::Taxonomy::Batch

  THREAD_KEY = :tw_taxonomy_batch

  # @return [Set] TaxonName ids
  attr_reader :seed_ids

  # @return [Shared::Taxonomy::Batch, nil]
  def self.current
    Utilities::ThreadStore[THREAD_KEY]
  end

  # @return [Boolean]
  def self.active?
    !current.nil?
  end

  # Record seeds from an object that would otherwise cascade.
  # @return [Boolean] true if recorded (i.e. a batch is active)
  def self.defer(object)
    return false unless (b = current)
    b.add(object)
    true
  end

  # @param async [Boolean] enqueue the rebuild rather than running it
  # @yield [Shared::Taxonomy::Batch]
  # @return [Hash, nil] see Shared::Taxonomy::Rebuild#run, nil if nested or async
  def self.run(async: false)
    return yield(current) if active?

    batch = new
    Utilities::ThreadStore[THREAD_KEY] = batch

    begin
      yield batch
    ensure
      Utilities::ThreadStore[THREAD_KEY] = nil
    end

    batch.finish(async:)
  end

  def initialize
    @seed_ids = Set.new
  end

  # @param object [#taxonomy_seed_taxon_name_ids]
  def add(object)
    @seed_ids.merge(object.taxonomy_seed_taxon_name_ids.compact)
    self
  end

  # @return [Shared::Taxonomy::Scope]
  def scope
    Shared::Taxonomy::Scope.new(taxon_name_ids: seed_ids, max_nodes: nil)
  end

  def finish(async: false)
    return nil if seed_ids.empty?

    if async
      TaxonomyRebuildJob.perform_later(seed_ids.to_a)
      nil
    else
      Shared::Taxonomy::Rebuild.new(scope.taxon_name_ids).run
    end
  end
end
