# See Shared::Taxonomy (#5213)
module Role::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  def taxonomy_seed_taxon_name_ids
    case role_object_type
    when 'TaxonName'
      [role_object_id]
    when 'Source'
      role_object&.taxonomy_seed_taxon_name_ids || []
    else
      []
    end
  end
end
