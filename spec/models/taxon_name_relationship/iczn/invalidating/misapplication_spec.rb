require 'rails_helper'

describe TaxonNameRelationship::Iczn::Invalidating::Misapplication, type: :model, group: [:nomenclature] do
  include_context 'iczn hierarchy'

  specify 'ICZN species misapplication' do
    sp = Protonym.create(rank_class: Ranks.lookup(:iczn, :species), name: 'vitata', verbatim_author: 'Smith', year_of_publication: 2000, parent: genus)
    sp.iczn_set_as_misapplication_of = species
    expect(sp.save).to be_truthy
    expect(sp.cached_author_year).to eq('Smith, 2000 non McAtee, 1830')
  end

  context 'author of the misapplication' do
    include_context 'author dependants'

    specify 'includes the misapplied name when the relationship is created' do
      expect(misapplication.reload.cached_author_year).to eq('Jones, 2000 non Smith, 1900')
      expect(misapplication.cached_author).to eq('Jones non Smith')
    end

    specify 'follows the misapplied name' do
      Protonym.find(species.id).update!(verbatim_author: 'Black')
      expect(misapplication.reload.cached_author_year).to eq('Jones, 2000 non Black, 1900')
      expect(misapplication.cached_author).to eq('Jones non Black')
    end
  end
end
