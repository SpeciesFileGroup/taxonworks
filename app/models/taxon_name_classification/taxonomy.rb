# See Shared::Taxonomy (#5213)
module TaxonNameClassification::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  def taxonomy_seed_taxon_name_ids
    [taxon_name_id].compact
  end
end
