# A Georeference derived from metadata on an iNaturalist result
# as interpreted by lib/vendor/inaturalist.rb
#
# point only
#
class Georeference::Inaturalist < Georeference

  def dwc_georeference_attributes
    h = {}
    super(h)
    h.merge!(
      georeferenceSources: 'iNaturalist'
    )
    h[:georeferenceRemarks] = 'Created from a TaxonWorks interface that imports from iNaturalist.' if h[:georeferenceRemarks].blank?
    h[:georeferenceProtocol] = 'Extracted from iNaturalist API based on an iNaturalist observationID' if h[:georeferenceProtocol].blank?
    h
  end

end
