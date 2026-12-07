# Rebuilds TaxonName cached values for the scope of the given seeds,
# see Shared::Taxonomy::Batch (#5213).
class TaxonomyRebuildJob < ApplicationJob
  queue_as :cache

  # @param seed_ids [Array] TaxonName ids
  def perform(seed_ids)
    ids = Shared::Taxonomy::Scope.new(taxon_name_ids: seed_ids, max_nodes: nil).taxon_name_ids
    Shared::Taxonomy::Rebuild.new(ids).run
  end
end
