# See Shared::Taxonomy (#5213)
module TaxonNameRelationship::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  def taxonomy_seed_taxon_name_ids
    [subject_taxon_name_id, object_taxon_name_id].compact.uniq
  end
end
