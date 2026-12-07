require 'rails_helper'

describe Protonym, type: :model, group: [:nomenclature, :protonym] do

  let(:protonym) { Protonym.new }
  let(:root) { FactoryBot.create(:root_taxon_name) }

  context 'methods' do
    specify 'is_fassil' do
      g = FactoryBot.create(:relationship_genus)
      expect(g.is_fossil?).to be_falsey
      FactoryBot.create(:taxon_name_classification, taxon_name: g, type: 'TaxonNameClassification::Iczn::Fossil')
      g.reload
      expect(g.is_fossil?).to be_truthy
    end

    specify 'family_group_base' do
      expect(Protonym.family_group_base('Cicadellidae')).to eq('Cicadell')
      expect(Protonym.family_group_base('Cicadellae')).to eq('Cicadellae')
    end

    specify 'family_group_name_at_rank' do
      expect(Protonym.family_group_name_at_rank('Cicadellidae', 'tribe')).to eq('Cicadellini')
      expect(Protonym.family_group_name_at_rank('Cicadellae', 'tribe')).to eq('Cicadellae')
    end

    specify 'all_generic_placements' do
      family = FactoryBot.create(:relationship_family)
      genus = FactoryBot.create(:relationship_genus, name: 'Aus', parent: family)
      genus1 = FactoryBot.create(:relationship_genus, name: 'Bus', parent: family)
      genus2 = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
      genus3 = FactoryBot.create(:relationship_genus, name: 'Dus', parent: family)
      species = FactoryBot.create(:iczn_species, parent: genus)
      species.reload
      expect(species.all_generic_placements).to eq(['Aus'])
      species.original_genus = genus1
      species.reload
      expect(species.all_generic_placements.sort).to eq(['Aus', 'Bus'])
      combination = Combination.new(genus: genus2, species: species)
      expect(combination.save).to be_truthy
      species.reload
      expect(species.all_generic_placements.sort).to eq(['Aus', 'Bus', 'Cus'])
      combination1 = Combination.new(genus: genus3, species: species)
      expect(combination1.save).to be_truthy
      species.reload
      expect(species.all_generic_placements.sort).to eq(['Aus', 'Bus', 'Cus', 'Dus'])
    end

    context 'predicted_child_rank' do
      let(:order) { FactoryBot.build(:iczn_order, name: 'Hemiptera') }
      let(:family) { FactoryBot.build(:iczn_family, name: 'Cicadellidae', parent: order) }
      let(:genus) { FactoryBot.build(:iczn_genus, name: 'Cicadella', parent: family) }
      let(:species) { FactoryBot.build(:iczn_species, name: 'viridis', parent: genus) }

      specify 'predict family' do
        expect(order.predicted_child_rank('Delphacidae')).to eq(NomenclaturalRank::Iczn::FamilyGroup::Family)
      end

      specify 'predict tribe' do
        expect(family.predicted_child_rank('Delphacini')).to eq(NomenclaturalRank::Iczn::FamilyGroup::Tribe)
      end

      specify 'predict genus' do
        expect(family.predicted_child_rank('Aus')).to eq(NomenclaturalRank::Iczn::GenusGroup::Genus)
      end

      specify 'predict subgenus' do
        expect(genus.predicted_child_rank('Aus')).to eq(NomenclaturalRank::Iczn::GenusGroup::Subgenus)
      end

      specify 'predict species' do
        expect(genus.predicted_child_rank('aus')).to eq(NomenclaturalRank::Iczn::SpeciesGroup::Species)
      end

      specify 'predict subspecies' do
        expect(species.predicted_child_rank('aus')).to eq(NomenclaturalRank::Iczn::SpeciesGroup::Subspecies)
      end
    end

    context 'coordinated names' do
      include_context 'iczn hierarchy'

      def name(name, rank, parent)
        Protonym.create!(name:, rank_class: Ranks.lookup(:iczn, rank), parent:)
      end

      let!(:family) { name('Cicadellidae', :family, order) }
      let!(:subfamily) { name('Cicadellinae', :subfamily, family) }
      let!(:tribe) { name('Cicadellini', :tribe, subfamily) }
      let!(:tribe1) { name('Proconiini', :tribe, subfamily) }
      let!(:genus) { name('Aus', :genus, tribe) }
      let!(:genus1) { name('Bus', :genus, tribe) }
      let!(:subgenus) { name('Aus', :subgenus, genus) }
      let!(:species) { name('aus', :species, subgenus) }
      let!(:subspecies) { name('aus', :subspecies, species) }
      let!(:subspecies1) { name('bus', :subspecies, species) }

      def coordinated(taxon_name)
        taxon_name.reload.list_of_coordinated_names.sort_by(&:id)
      end

      specify 'list_of_coordinated_names, family group' do
        expect(coordinated(family)).to eq([subfamily, tribe])
        expect(coordinated(subfamily)).to eq([family, tribe])
        expect(coordinated(tribe)).to eq([family, subfamily])
      end

      specify 'list_of_coordinated_names, genus group' do
        expect(coordinated(genus)).to eq([subgenus])
        expect(coordinated(subgenus)).to eq([genus])
      end

      specify 'list_of_coordinated_names, species group' do
        expect(coordinated(species)).to eq([subspecies])
        expect(coordinated(subspecies)).to eq([species])
      end

      specify 'list_of_coordinated_names, names without coordinates' do
        expect(coordinated(tribe1)).to be_empty
        expect(coordinated(genus1)).to be_empty
        expect(coordinated(subspecies1)).to be_empty
      end

      specify 'lowest_rank_coordinated_taxon, family group' do
        expect(family.reload.lowest_rank_coordinated_taxon).to eq(tribe)
        expect(tribe.reload.lowest_rank_coordinated_taxon).to eq(tribe)
      end

      specify 'lowest_rank_coordinated_taxon, genus group' do
        expect(genus.reload.lowest_rank_coordinated_taxon).to eq(subgenus)
        expect(subgenus.reload.lowest_rank_coordinated_taxon).to eq(subgenus)
      end

      specify 'lowest_rank_coordinated_taxon, species group' do
        expect(species.reload.lowest_rank_coordinated_taxon).to eq(subspecies)
        expect(subspecies.reload.lowest_rank_coordinated_taxon).to eq(subspecies)
      end

      specify 'ancestors_and_descendants' do
        a = genus.reload.ancestors_and_descendants.sort_by{|i| i.id}
        a.delete(root)
        expect(a).to eq([kingdom, phylum, taxon_class, order, family, subfamily, tribe, subgenus, species, subspecies, subspecies1])
      end
    end

    context 'get_primary_type' do
      specify 'primary' do
        type = FactoryBot.create(:valid_type_material)
        expect(type.protonym.get_primary_type).to eq([type])
      end

      specify 'syntypes' do
        type1 = FactoryBot.create(:syntype_type_material)
        p = type1.protonym
        type2 = FactoryBot.create(:syntype_type_material, protonym: p)
        expect(p).to eq(type2.protonym)
        p.reload
        expect(p.get_primary_type.sort_by{|i| i.id}).to eq([type1, type2])
      end
    end

    specify 'has_same_primary_types' do
      species1 = FactoryBot.create(:relationship_species)
      species2 = FactoryBot.create(:relationship_species, parent: species1.ancestor_at_rank('genus'))
      species1.reload
      expect(species1.has_same_primary_type(species2)).to be_truthy
      type1 = FactoryBot.create(:valid_type_material, protonym: species1)
      species1.reload
      expect(species1.has_same_primary_type(species2)).to be_falsey
      type2 = FactoryBot.create(:valid_type_material, protonym: species2)
      species1.reload
      expect(species1.has_same_primary_type(species2)).to be_falsey
      type2.collection_object_id = type1.collection_object_id
      type2.save
      species1.reload
      expect(species1.has_same_primary_type(species2)).to be_truthy
    end

    specify 'iczn_set_as_incorrect_original_spelling_of_relationship' do
      species1 = FactoryBot.create(:relationship_species, name: 'aus')
      species2 = FactoryBot.create(:relationship_species, name: 'bus', parent: species1.ancestor_at_rank('genus'))
      relationship = TaxonNameRelationship.create(subject_taxon_name: species2, object_taxon_name: species1, type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::IncorrectOriginalSpelling')
      species1.reload
      species2.reload
      expect(species1.iczn_set_as_incorrect_original_spelling_of_relationship).to be_falsey
      expect(species2.iczn_set_as_incorrect_original_spelling_of_relationship).to eq(relationship)
    end

    specify 'iczn_uncertain_placement_relationship' do
      family = FactoryBot.create(:relationship_family)
      species = FactoryBot.create(:relationship_species, parent: family)
      expect(species.iczn_uncertain_placement_relationship).to be_falsey
      relationship = TaxonNameRelationship.create(subject_taxon_name: species, object_taxon_name: family, type: 'TaxonNameRelationship::Iczn::Validating::UncertainPlacement')
      species.reload
      expect(species.iczn_uncertain_placement_relationship).to eq(relationship)
    end

    context '#original_combination_relationships_and_stubs' do
      let(:genus) { FactoryBot.create(:relationship_genus) }
      let(:subgenus) { FactoryBot.create(:iczn_subgenus, parent: genus) }
      let(:species) { FactoryBot.create(:relationship_species, parent: subgenus) }
      let(:subspecies) { FactoryBot.create(:iczn_subspecies, parent: species) }
      let!(:r1) { TaxonNameRelationship.create(subject_taxon_name: genus, object_taxon_name: subspecies, type: 'TaxonNameRelationship::OriginalCombination::OriginalGenus') }
      let!(:r2) { TaxonNameRelationship.create(subject_taxon_name: subgenus, object_taxon_name: subspecies, type: 'TaxonNameRelationship::OriginalCombination::OriginalSubgenus') }
      let(:stubs) { subspecies.reload.original_combination_relationships_and_stubs }

      specify 'existing relationships come first' do
        expect(stubs.count).to eq(6)
        expect(stubs[0]).to eq(r1)
        expect(stubs[1]).to eq(r2)
      end

      specify 'stubs follow for the missing ranks' do
        expect(stubs[2].subject_taxon_name_id).to be_falsey
        expect(stubs[2].object_taxon_name_id).to eq(subspecies.id)
        expect(stubs[2].type).to eq('TaxonNameRelationship::OriginalCombination::OriginalSpecies')
      end
    end
  end

  context 'list_of_coordinated_names excludes invalid names' do
    let(:root) { FactoryBot.create(:root_taxon_name) }
    let(:g1) { Protonym.create!(name: 'Aus', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }
    let(:g2) { Protonym.create!(name: 'Aus', parent: g1, rank_class: Ranks.lookup(:iczn, :subgenus)) }

    specify 'list_of_coordinated_names' do
      g3 = Protonym.create!(name: 'Aus', parent: g1, rank_class: Ranks.lookup(:iczn, :subgenus))
      c1 = TaxonNameClassification::Iczn::Unavailable::NomenNudum.create!(taxon_name: g3)
      expect(g3.cached_is_valid).to be_falsey
      expect(g3.list_of_coordinated_names.count).to eq(0)
      expect(g2.list_of_coordinated_names.count).to eq(1)
      expect(g1.list_of_coordinated_names.count).to eq(1)
    end

  end

  context 'original combinations' do
    context '#original_combination_class_relationships' do
      let(:t) { Protonym.new } 

      specify 'for iczn Genus' do
        t.rank_class = NomenclaturalRank::Iczn::GenusGroup::Genus
        expect(t.original_combination_class_relationships.collect{|a| a.inverse_assignment_method}.sort).to eq( [:original_genus, :original_subgenus] )
      end

      specify 'for iczn Subgenus' do
        t.rank_class = NomenclaturalRank::Iczn::GenusGroup::Subgenus
        expect(t.original_combination_class_relationships.collect{|a| a.inverse_assignment_method}.sort).to eq( [:original_genus, :original_subgenus] )
      end

      specify 'for iczn species' do
        t.rank_class = NomenclaturalRank::Iczn::SpeciesGroup::Species 
        expect(t.original_combination_class_relationships.collect{|a| a.inverse_assignment_method}.sort).to eq( [:original_form, :original_genus, :original_species, :original_subgenus, :original_subspecies, :original_variety] )
      end

      specify 'for iczn subspecies' do
        t.rank_class = NomenclaturalRank::Iczn::SpeciesGroup::Subspecies 
        expect(t.original_combination_class_relationships.collect{|a| a.inverse_assignment_method}.sort).to eq( [:original_form, :original_genus, :original_species, :original_subgenus, :original_subspecies, :original_variety] )
      end
    end
  end
end
