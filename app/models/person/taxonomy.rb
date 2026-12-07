# See Shared::Taxonomy (#5213)
module Person::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  def taxonomy_seed_taxon_name_ids
    return [] unless persisted?

    r = ::Role.where(person_id: id)

    (
      r.where(role_object_type: 'TaxonName').distinct.pluck(:role_object_id) +
      ::Source.taxonomy_seed_taxon_name_ids_for(r.where(role_object_type: 'Source').select(:role_object_id))
    ).uniq
  end
end
