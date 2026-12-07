# Hooks a class into the nomenclatural network that drives TaxonName cached
# values (#5213).
#
# Classes whose changes impact TaxonName cached values include this (via their
# per-class concern, e.g. TaxonNameRelationship::Taxonomy) and define
# `taxonomy_seed_taxon_name_ids`, the TaxonNames *directly* impacted by a change
# to the object. Everything reachable from those seeds is the object's scope.
#
#   taxon_name_relationship.taxonomy_scope.counts # => {protonym: 12, combination: 3, total: 15}
#   source.taxonomy_impact # => 214
#
# The classification Hash formerly provided here is now Shared::Taxonomy::Classification.
#
module Shared::Taxonomy
  extend ActiveSupport::Concern

  class_methods do
    # @param objects [Enumerable] instances of the including class
    # @return [Shared::Taxonomy::Scope]
    def taxonomy_scope_for(objects, max_nodes: Shared::Taxonomy::Scope::MAX_NODES)
      Shared::Taxonomy::Scope.new(
        taxon_name_ids: objects.flat_map(&:taxonomy_seed_taxon_name_ids),
        max_nodes:
      )
    end
  end

  # @return [Array] of TaxonName ids directly impacted by a change to this object.
  #   Defined in per-class concerns.
  def taxonomy_seed_taxon_name_ids
    []
  end

  # @param reset [Boolean] recompute
  # @return [Shared::Taxonomy::Scope]
  #   the TaxonNames whose cached values may change if this object changes (an upper bound)
  def taxonomy_scope(reset = false)
    @taxonomy_scope = nil if reset
    @taxonomy_scope ||= Shared::Taxonomy::Scope.new(taxon_name_ids: taxonomy_seed_taxon_name_ids)
  end

  # @param cache [Boolean] when true read/write the estimate from Rails.cache (Solid Cache in production)
  # @return [Integer]
  #   the number of TaxonNames whose cached values may change if this object changes
  def taxonomy_impact(cache: false)
    return taxonomy_scope.to_i unless cache && persisted?
    Rails.cache.fetch(taxonomy_impact_cache_key, expires_in: 1.day) { taxonomy_scope.to_i }
  end

  # @return [String]
  def taxonomy_impact_cache_key
    "taxonomy_impact/#{self.class.base_class.name}/#{id}"
  end
end
