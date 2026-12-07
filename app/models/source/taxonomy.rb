# See Shared::Taxonomy (#5213)
module Source::Taxonomy
  extend ActiveSupport::Concern
  include Shared::Taxonomy

  class_methods do
    # @param source_ids [Array]
    # @return [Array] TaxonName ids cited by these sources, directly or through
    #   TaxonNameRelationships and TaxonNameClassifications
    def taxonomy_seed_taxon_name_ids_for(source_ids)
      c = ::Citation.where(source_id: source_ids)

      (
        c.where(citation_object_type: 'TaxonName').distinct.pluck(:citation_object_id) +
        ::TaxonNameRelationship.joins(:citations).merge(c).distinct.pluck(:subject_taxon_name_id, :object_taxon_name_id).flatten +
        ::TaxonNameClassification.joins(:citations).merge(c).distinct.pluck(:taxon_name_id)
      ).uniq
    end
  end

  def taxonomy_seed_taxon_name_ids
    return [] unless persisted?
    self.class.taxonomy_seed_taxon_name_ids_for([id])
  end
end
