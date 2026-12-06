require 'rails_helper'

describe TaxonNameRelationship::Iczn::Invalidating::Misapplication, type: :model, group: [:nomenclature] do
  include_context 'iczn hierarchy'

  specify 'ICZN species misapplication' do
    sp = Protonym.create(rank_class: Ranks.lookup(:iczn, :species), name: 'vitata', verbatim_author: 'Smith', year_of_publication: 2000, parent: genus)
    sp.iczn_set_as_misapplication_of = species
    expect(sp.save).to be_truthy
    expect(sp.cached_author_year).to eq('Smith, 2000 non McAtee, 1830')
  end

end
