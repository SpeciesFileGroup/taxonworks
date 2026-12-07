# See Shared::Taxonomy (#5213)
#
# Also proxies selected getters used to build cached values to a
# Shared::Taxonomy::Store when one is attached. Each proxy must return
# exactly what its database equivalent returns.
#
module TaxonName::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  included do
    # @return [Shared::Taxonomy::Store, nil]
    #   when present (and this name is complete in it) getters read from memory
    attr_accessor :taxonomy_store

    # @return [Boolean]
    #   true while Shared::Taxonomy::Rebuild rebuilds this name, cascades are skipped
    attr_accessor :taxonomy_rebuilding

    # @return [Shared::Taxonomy::BulkUpdate, nil]
    #   when present #deferring_cached_writes adds to it rather than writing
    attr_accessor :taxonomy_bulk_update
  end

  def taxonomy_seed_taxon_name_ids
    persisted? ? [id] : []
  end

  # @return [Boolean]
  def taxonomy_store_complete?
    !taxonomy_store.nil? && taxonomy_store.complete?(id)
  end

  # Attach a Shared::Taxonomy::Store for this name alone while building its
  # own cached values, unless one is attached already. Descendants are not
  # loaded (they may be the whole subtree). Released before cascades, which
  # build their own.
  def with_taxonomy_store
    return yield if taxonomy_store || !persisted?

    store = Shared::Taxonomy::Store.new([self], descendants: false, complete_combination_protonyms: is_combination?)
    begin
      yield
    ensure
      store.release
    end
  end

  # Memoize for the life of an attached store, otherwise just yield.
  # !! Only for values derived from data that does not change within a cascade step.
  def taxonomy_memo(key, &block)
    return yield if taxonomy_store.nil?
    taxonomy_store.memo(id, key, &block)
  end

  # @param types [String, Array] exact TaxonNameRelationship types
  # @return [Array, ActiveRecord::Relation]
  #   relationships where this name is the subject; in both cases #first is the lowest id
  def subject_relationships_of_type(types)
    types = Array(types)
    if taxonomy_store_complete?
      taxonomy_store.relationships_as_subject(id).select { |r| types.include?(r.type) }
    else
      ::TaxonNameRelationship.where_subject_is_taxon_name(self).with_type_array(types)
    end
  end

  # @param types [String, Array] exact TaxonNameRelationship types
  # @return [Array, ActiveRecord::Relation]
  #   relationships where this name is the object; in both cases #first is the lowest id
  def object_relationships_of_type(types)
    types = Array(types)
    if taxonomy_store_complete?
      taxonomy_store.relationships_as_object(id).select { |r| types.include?(r.type) }
    else
      ::TaxonNameRelationship.where_object_is_taxon_name(self).with_type_array(types)
    end
  end

  # @return [Array of String, nil]
  #   TaxonNameClassification types when available in a store
  def taxonomy_classification_types
    taxonomy_store.classification_types(id) if taxonomy_store_complete?
  end

  # Overrides Shared::Citations#source_nomenclature_date
  def source_nomenclature_date
    return super unless taxonomy_store_complete?
    taxonomy_store.original_source_nomenclature_date(id)
  end
end
