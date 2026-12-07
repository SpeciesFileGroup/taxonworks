# A species (Aus bus, Smith 1900 through its original Source) and the names
# whose author cached values derive from it:
#
# * a Combination (Cus bus), its author is that of its species
# * a misspelling (Aus buss), its author is that of the name it misspells
# * a misapplication (Cus bus Jones, 2000), its author includes "non <author of the species>"
#
# `author_values` are the author cached values stored, `calculated_author_values`
# those #set_cached calculates (the oracle).
shared_context 'author dependants' do
  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
  let(:other_genus) { Protonym.create!(name: 'Cus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }

  let(:source) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1900) }
  let!(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus, origin_citation_attributes: {source:}) }

  let!(:combination) { Combination.create!(genus: other_genus, species:) }

  let!(:misspelling) do
    Protonym.create!(name: 'buss', rank_class: Ranks.lookup(:iczn, :species), parent: genus).tap do |s|
      TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling.create!(subject_taxon_name: s, object_taxon_name: species)
    end
  end

  let!(:misapplication) do
    Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: other_genus, verbatim_author: 'Jones', year_of_publication: 2000).tap do |s|
      TaxonNameRelationship::Iczn::Invalidating::Misapplication.create!(subject_taxon_name: s, object_taxon_name: species)
    end
  end

  def author_values(taxon_name)
    taxon_name.reload.slice(:cached_author_year, :cached_author, :cached_nomenclature_date).symbolize_keys
  end

  def calculated_author_values(taxon_name)
    TaxonName.find(taxon_name.id).send(:set_cached)
    author_values(taxon_name)
  end
end
