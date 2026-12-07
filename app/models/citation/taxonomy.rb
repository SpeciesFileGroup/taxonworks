# See Shared::Taxonomy (#5213)
module Citation::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  def taxonomy_seed_taxon_name_ids
    case citation_object_type
    when 'TaxonName'
      [citation_object_id]
    when 'TaxonNameRelationship', 'TaxonNameClassification'
      citation_object&.taxonomy_seed_taxon_name_ids || []
    else
      []
    end
  end
end
