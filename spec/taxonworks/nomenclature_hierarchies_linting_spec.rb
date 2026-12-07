require 'rails_helper'

# Meta-tests of the nomenclature testing hierarchies, see spec/taxonworks/factory_linting_spec.rb
# Run with TAXONWORKS_TEST_LINTING=true (or `rspec ... -t lint:true`).
#
# * The shared contexts (spec/support/shared_contexts/shared_nomenclature_hierarchies.rb)
#   build exactly what their parentless factories build.
# * Every name the hierarchy factories build is valid.
describe 'Nomenclature testing hierarchies', type: :model, lint: true, group: :lint do

  def lineage(taxon_name)
    taxon_name.self_and_ancestors.reorder(:id).map do |t|
      [t.name, t.rank_class.to_s, t.verbatim_author, t.year_of_publication, t.source&.year, t.cached, t.cached_author_year, t.cached_nomenclature_date]
    end
  end

  def factory_lineage(factory)
    t = FactoryBot.create(factory)
    l = lineage(t)
    TaxonName.where(id: t.self_and_ancestors.select(:id)).delete_all # leave a clean project for the context
    l
  end

  context 'iczn hierarchy' do
    include_context 'iczn hierarchy'

    specify 'matches :iczn_subspecies' do
      expected = factory_lineage(:iczn_subspecies)
      expect(lineage(subspecies)).to eq(expected)
    end
  end

  context 'iczn relationship hierarchy' do
    include_context 'iczn relationship hierarchy'

    specify 'matches :relationship_species' do
      expected = factory_lineage(:relationship_species)
      expect(lineage(species)).to eq(expected)
    end
  end

  context 'icn hierarchy' do
    include_context 'icn hierarchy'

    specify 'matches :icn_variety' do
      expected = factory_lineage(:icn_variety)
      expect(lineage(icn_variety)).to eq(expected)
    end
  end

  context 'factory hierarchies build valid names' do
    include_context 'iczn hierarchy'

    specify 'is building all related names for respective models' do
      expect(subspecies.ancestors.length).to be >= 10
      (subspecies.ancestors + [subspecies]).each do |i|
        if i.name != 'Root'
          expect(i.valid?).to be_truthy, "#{i.name} is not valid [#{i.errors.messages}], and is expected to be so- was your test db reset properly?"
        end
      end
    end

    specify 'ICN' do
      variety = FactoryBot.create(:icn_variety)
      expect(variety.ancestors.length).to be >= 17
      (variety.ancestors + [variety]).each do |i|
        if i.name != 'Root'
          expect(i.valid?).to be_truthy, "#{i.name} is not valid [#{i.errors.messages}], and is expected to be so- was your test db reset properly?"
        end
      end

      expect(variety.root.id).to eq(species.root.id)
    end

  end
end
