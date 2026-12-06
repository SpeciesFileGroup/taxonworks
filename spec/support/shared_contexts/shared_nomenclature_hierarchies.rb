# Testing hierarchies for nomenclature specs.
#
# Each rank is a lazy `let`, built top-down from the same factories (and so
# the same names, authors, years and Sources) as the corresponding parentless
# factory, e.g. `FactoryBot.create(:iczn_subspecies)`. An example builds only
# down to the deepest rank it references.
#
# Prefer a small hierarchy written in the spec (root plus the 1-3 names an
# example needs) when only a specific rank matters.
#
# See spec/factories/protonym_factory.rb

# Root, Animalia, Arthropoda, Insecta, Hemiptera, Cicadellidae, Typhlocybinae,
# Erythroneurini, Erythroneurina, Erythroneura, Erythroneura (subgenus), vitis, vitata.
# Family and below each have their own original Source.
#
# Most of the cost of this hierarchy is its Sources. When examples depend only
# on names and ranks, override `let(:iczn_hierarchy_sources) { false }`.
shared_context 'iczn hierarchy' do
  let(:iczn_hierarchy_sources) { true }

  # As the factories' :parent_is_root trait, use the project's root when one exists
  let(:root) { TaxonName.find_by(project_id: Current.project_id, parent_id: nil) || FactoryBot.create(:root_taxon_name) }
  let(:kingdom) { FactoryBot.create(:iczn_kingdom, parent: root) }
  let(:phylum) { FactoryBot.create(:iczn_phylum, parent: kingdom) }
  let(:taxon_class) { FactoryBot.create(:iczn_class, parent: phylum) }
  let(:order) { FactoryBot.create(:iczn_order, parent: taxon_class) }
  let(:family) { iczn_hierarchy_name(:iczn_family, order) }
  let(:subfamily) { iczn_hierarchy_name(:iczn_subfamily, family) }
  let(:tribe) { iczn_hierarchy_name(:iczn_tribe, subfamily) }
  let(:subtribe) { iczn_hierarchy_name(:iczn_subtribe, tribe) }
  let(:genus) { iczn_hierarchy_name(:iczn_genus, subtribe) }
  let(:subgenus) { iczn_hierarchy_name(:iczn_subgenus, genus) }
  let(:species) { iczn_hierarchy_name(:iczn_species, subgenus) }
  let(:subspecies) { iczn_hierarchy_name(:iczn_subspecies, species) }

  def iczn_hierarchy_name(factory, parent)
    return FactoryBot.create(factory, parent:) if iczn_hierarchy_sources
    FactoryBot.create(factory, parent:, source: nil)
  end
end

# Root, Animalia, Erythroneuridae, Erythroneura, vitis. No Sources.
shared_context 'iczn relationship hierarchy' do
  # As the factories' :parent_is_root trait, use the project's root when one exists
  let(:root) { TaxonName.find_by(project_id: Current.project_id, parent_id: nil) || FactoryBot.create(:root_taxon_name) }
  let(:kingdom) { FactoryBot.create(:iczn_kingdom, parent: root) }
  let(:family) { FactoryBot.create(:relationship_family, parent: kingdom) }
  let(:genus) { FactoryBot.create(:relationship_genus, parent: family) }
  let(:species) { FactoryBot.create(:relationship_species, parent: genus) }
end

# Root, Plantae .. Aus (Aus) aaa subsp. bbb var. ccc
shared_context 'icn hierarchy' do
  # As the factories' :parent_is_root trait, use the project's root when one exists
  let(:root) { TaxonName.find_by(project_id: Current.project_id, parent_id: nil) || FactoryBot.create(:root_taxon_name) }
  let(:icn_kingdom) { FactoryBot.create(:icn_kingdom, parent: root) }
  let(:icn_phylum) { FactoryBot.create(:icn_phylum, parent: icn_kingdom) }
  let(:icn_subphylum) { FactoryBot.create(:icn_subphylum, parent: icn_phylum) }
  let(:icn_class) { FactoryBot.create(:icn_class, parent: icn_subphylum) }
  let(:icn_subclass) { FactoryBot.create(:icn_subclass, parent: icn_class) }
  let(:icn_order) { FactoryBot.create(:icn_order, parent: icn_subclass) }
  let(:icn_suborder) { FactoryBot.create(:icn_suborder, parent: icn_order) }
  let(:icn_family) { FactoryBot.create(:icn_family, parent: icn_suborder) }
  let(:icn_subfamily) { FactoryBot.create(:icn_subfamily, parent: icn_family) }
  let(:icn_tribe) { FactoryBot.create(:icn_tribe, parent: icn_subfamily) }
  let(:icn_subtribe) { FactoryBot.create(:icn_subtribe, parent: icn_tribe) }
  let(:icn_genus) { FactoryBot.create(:icn_genus, parent: icn_subtribe) }
  let(:icn_subgenus) { FactoryBot.create(:icn_subgenus, parent: icn_genus) }
  let(:icn_section) { FactoryBot.create(:icn_section, parent: icn_subgenus) }
  let(:icn_series) { FactoryBot.create(:icn_series, parent: icn_section) }
  let(:icn_species) { FactoryBot.create(:icn_species, parent: icn_series) }
  let(:icn_subspecies) { FactoryBot.create(:icn_subspecies, parent: icn_species) }
  let(:icn_variety) { FactoryBot.create(:icn_variety, parent: icn_subspecies) }
end
