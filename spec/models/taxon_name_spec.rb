require 'rails_helper'
require 'support/debug/taxon_names'

describe TaxonName, type: :model, group: [:nomenclature] do

  let(:taxon_name) { TaxonName.new }

  context 'with the iczn hierarchy' do
    include_context 'iczn hierarchy'

    specify '#related_relationships' do
      expect(species.related_relationships).to eq([])
    end

    specify '#related_relationships 2' do
      species.related_relationships = nil
      expect(species.related_relationships).to eq([])
    end

    specify '#related_relationships 3' do
      species.original_genus = genus
      expect(species.related_relationships).to contain_exactly(species.original_genus_relationship)
    end

    specify '#related_relationships 4' do
      species.original_genus = genus
      species.related_relationships = nil
      expect(species.related_relationships).to contain_exactly(species.original_genus_relationship)
    end

    specify '#related_relationships are reset to nil on reload' do
      species.original_genus = genus
      species.related_relationships # setter hit

      species.original_genus_relationship.destroy! # relationship hit

      # This reload tests the reload(*) extension.
      expect(species.reload.related_relationships).to eq([])
    end
  end

  context '#year_of_publication' do
    specify 'format 1' do
      taxon_name.year_of_publication = 123
      taxon_name.valid?
      expect(taxon_name.errors[:year_of_publication]).to_not be_empty
    end

    specify 'format 2' do
      taxon_name.year_of_publication = '123'
      taxon_name.valid?
      expect(taxon_name.errors[:year_of_publication]).to_not be_empty
    end

    specify 'format 3' do
      taxon_name.year_of_publication = nil
      taxon_name.valid?
      expect(taxon_name.errors[:year_of_publication]).to be_empty
    end

    specify 'format 4' do
      taxon_name.year_of_publication = 1920
      taxon_name.valid?
      expect(taxon_name.errors[:year_of_publication]).to be_empty
    end

    specify 'format 5' do
      taxon_name.year_of_publication = 2999
      taxon_name.valid?
      expect(taxon_name.errors[:year_of_publication]).to_not be_empty
    end
  end

  context 'validation' do
    before { taxon_name.valid? }

    specify 'type is required, do not instantiate TaxonName' do
      expect(taxon_name.errors.include?(:type)).to be_truthy
    end

    context 'source' do
      specify 'when provided, is type Source::Bibtex' do
        h  = FactoryBot.build(:source_human)
        taxon_name.source = h
        taxon_name.valid?
        expect(taxon_name.errors.include?(:base)).to be_truthy
        b = FactoryBot.build(:source_bibtex)
        taxon_name.source = b
        taxon_name.valid?

        expect(taxon_name.errors.include?(:base)).to be_falsey # was source_id
      end
    end

  end

  context 'a clean slate' do

    # A Hierarchy
    let(:root1) { FactoryBot.create(:root_taxon_name) }
    let(:klass) { Protonym.create!(name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class), parent: root1) }
    let(:order) { Protonym.create!(name: 'Hemiptera', rank_class: Ranks.lookup(:iczn, :order), parent: klass) }
    let(:family) { Protonym.create!(name: 'Cicadellidae', rank_class: Ranks.lookup(:iczn, :family), parent: order) }
    let(:subfamily) { Protonym.create!(name: 'Typhlocybinae', rank_class: Ranks.lookup(:iczn, :subfamily), parent: family) }
    let(:tribe) { Protonym.create!(name: 'Erythroneurini', rank_class: Ranks.lookup(:iczn, :tribe), parent: subfamily) }
    let(:genus) { Protonym.create!(name: 'Erythroneura', rank_class: Ranks.lookup(:iczn, :genus), parent: tribe) }
    let(:subgenus) { Protonym.create!(name: 'Erythroneura', rank_class: Ranks.lookup(:iczn, :subgenus), parent: genus) }
    let(:species) { Protonym.create!(name: 'vitis', rank_class: Ranks.lookup(:iczn, :species), parent: subgenus) }

    # "Free" names, linked only to root
    let(:other_species) { Protonym.create!(name: 'afafa', rank_class: Ranks.lookup(:iczn, :species), parent: root1) }

    context 'with a heirarchy created' do
      before {species} # create the full hierarchy

      context 'recent use' do
        let!(:tc1) { TaxonNameClassification::Iczn::Available::Invalid.create!(taxon_name: species) }
        let!(:tr1) { TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(subject_taxon_name: genus, object_taxon_name: subgenus ) }

        # This isn't recent!
        let!(:tr2) { TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(
          subject_taxon_name: tribe,
          object_taxon_name: subfamily,
          created_at: 1.month.ago,
          updated_at: 1.month.ago ) }

        let(:user_id) { species.created_by_id }
        let(:project_id) { species.project_id }

        specify '.used_recently' do
          expect(TaxonName.used_recently(user_id, project_id).count).to eq(6)
        end

        # everything is recent
        specify '.used_recently_in_classifications' do
          expect(TaxonName.used_recently_in_classifications(user_id, project_id).map(&:id)).to contain_exactly(species.id)
        end

        specify '.used_recently_in_relationships' do
          expect(TaxonName.used_recently_in_relationships(user_id, project_id).map(&:id)).to contain_exactly(subgenus.id, genus.id)
        end

        specify '.select_optimized' do
          expect(TaxonName.select_optimized(user_id, project_id)).to be_truthy
        end
      end

    end

    context 'instance methods' do

      specify '#genderized_name 1' do
        expect(genus.genderized_name).to eq('Erythroneura')
      end

      specify '#genderized_name 2' do
        expect(genus.genderized_name(:masculine)).to eq('Erythroneura')
      end

      context 'returning related combinations' do
        let(:c1) { FactoryBot.build(:combination, parent: root1) }
        let(:c2) { FactoryBot.build(:combination, parent: root1) }

        before do
          c1.genus = genus
          c2.genus = genus
          c2.subgenus = subgenus
          c1.save
          c2.save
        end

        specify '#combination_list_all' do
          expect(genus.combination_list_all).to include(c1, c2)
          expect(subgenus.combination_list_all).to eq([c2])
        end

        specify '#combination_list_self' do
          expect(genus.combination_list_self).to eq([c1])
          expect(subgenus.combination_list_self).to eq([c2])
        end
      end

      context '#rank_class' do
        specify 'returns the passed value when not yet validated and not a NomenclaturalRank' do
          taxon_name.rank_class = 'foo'
          expect(taxon_name.rank_class).to eq('foo')
        end

        specify 'returns a NomenclaturalRank when available' do
          taxon_name.rank_class = Ranks.lookup(:iczn, 'order')
          expect(taxon_name.rank_class).to eq(NomenclaturalRank::Iczn::HigherClassificationGroup::Order)
          taxon_name.rank_class = Ranks.lookup(:icn, 'family')
          expect(taxon_name.rank_class).to eq(NomenclaturalRank::Icn::FamilyGroup::Family)
        end
      end

      context '#rank' do
        specify 'returns nil when not a NomenclaturalRank (i.e. invalidly_published)' do
          taxon_name.rank_class = 'foo'
          expect(taxon_name.rank).to be_nil
        end

        context 'returns vernacular when rank_class is a NomenclaturalRank (i.e. validly_published)' do
          specify 'for :iczn' do
            taxon_name.rank_class = Ranks.lookup(:iczn, 'order')
            expect(taxon_name.rank).to eq('order')
          end

          specify 'for :icn' do
            taxon_name.rank_class = Ranks.lookup(:icn, 'family')
            expect(taxon_name.rank).to eq('family')
          end
        end
      end

      context '#nomenclature_date' do

        let(:f2) { FactoryBot.create(:relationship_family, year_of_publication: 1950) }

        specify 'simple case' do
          expect(f2.nomenclature_date.year).to eq(1950)
        end

      end
    end

    context 'associations' do
      specify '#source (original)' do
        expect(taxon_name.source = Source.new).to be_truthy
      end

      specify '#valid_taxon_name' do
        expect(other_species.valid_taxon_name = Protonym.new).to be_truthy
      end

      specify '#taxon_name_relationships' do
        expect(taxon_name.taxon_name_relationships << TaxonNameRelationship.new).to be_truthy
      end

      context 'instance tests' do
        let(:type_of_genus) { Protonym.create(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: root1) }
        let(:original_genus) { Protonym.create(name: 'Cus', rank_class: Ranks.lookup(:iczn, :genus), parent: root1) }
        let!(:relationship1) { FactoryBot.create(:type_species_relationship, subject_taxon_name: species, object_taxon_name: type_of_genus) }
        let!(:relationship2) { TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: original_genus, object_taxon_name: species) }

        # TaxonNameRelationships in which the taxon name is the subject
        specify '#taxon_name_relationships' do
          expect(species.taxon_name_relationships.map(&:type_name)).to contain_exactly(relationship1.type_name)
        end

        # TaxonNameRelationships in which the taxon name is the subject OR object
        specify '#all_taxon_name_relationships' do
          expect(species.all_taxon_name_relationships.map(&:type_name)).to contain_exactly(relationship1.type_name, relationship2.type_name)
        end

        # TaxonNames related by all_taxon_name_relationships
        specify '#related_taxon_names' do
          expect(species.related_taxon_names.pluck(:id)).to contain_exactly(type_of_genus.id, original_genus.id)
        end

        context '#unavilable_or_invalid' do
          let!(:relationship) { TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: original_genus, object_taxon_name: type_of_genus) }

          specify 'subject is invalid' do
            expect(original_genus.unavailable_or_invalid?).to be_truthy
          end

          specify 'object is valid' do
            expect(type_of_genus.unavailable_or_invalid?).to be_falsey
          end
        end
      end
    end

    context '#gbif_status_array' do
      let(:t1) { Protonym.create(rank_class: Ranks.lookup(:iczn, :species), name: 'aus', parent: root1) }
      let(:t2) { Protonym.create(rank_class: Ranks.lookup(:iczn, :species), name: 'bus', parent: root1) }
      let!(:r2) { FactoryBot.create(:taxon_name_relationship, subject_taxon_name: t2, object_taxon_name: t1, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective') }

      specify 'valid species' do
        expect(t1.gbif_status_array).to eq(['valid'])
      end

      specify 'synonym' do
        expect(t2.gbif_status_array).to eq(['invalidum'])
      end

      specify 'nomen nudum' do
        c = FactoryBot.create(:taxon_name_classification, taxon_name: t2, type: 'TaxonNameClassification::Iczn::Unavailable::NomenNudum::ConditionallyProposedAfter1960')
        t2.reload
        expect(t2.gbif_status_array).to eq(['nudum'])
      end
    end

    context 'status string arrays' do
      let(:family) { Protonym.create!(name: 'Statusidae', rank_class: Ranks.lookup(:iczn, :family), parent: root1) }

      let!(:a) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
      let!(:b) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
      let!(:s) { TaxonNameClassification::Iczn::Unavailable.create(taxon_name: a) }
      let!(:r1) { TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: a, object_taxon_name: b) }

      specify '#combined_statuses' do
        expect(a.combined_statuses).to eq(['synonym', 'unavailable'])
      end

      specify '#statuses_from_classifications' do
        expect(a.statuses_from_classifications).to eq(['unavailable'])
      end

      specify '#status_from_relationships' do
        expect(a.statuses_from_relationships).to eq(['synonym'])
      end
    end

  end

  # Some observations:
  #  - reified ids are only for original combinations (for which we have no ID)
  #  - reified ids never reference gender changes because they are always in context of original combination, i.e. there is never a gender change
  context 'reified ids' do

    let(:root1) { FactoryBot.create(:root_taxon_name) }
    let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root1) }
    let(:genus1) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
    let(:genus2) { Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
    let(:subgenus) { Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :subgenus), parent: genus2) }
    let(:species) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus1) }

    # Same as current classification
    let(:c1) { Combination.create!(genus: genus1, species: species) }

    # Different than current classification
    let(:c2) { Combination.create!(genus: genus2, species: species) }

    let(:c3) { Combination.create!(genus: genus1, subgenus: genus2, species: species) }


    specify '#reified_id 1' do
      expect(family.reified_id).to eq(family.to_param)
    end

    specify '#reified_id 2' do
      expect(species.reified_id).to eq(species.to_param)
    end

    specify '#reified_id 3' do
      species.update!(verbatim_author: 'Smith')
      expect(species.reified_id).to eq(species.id.to_param)
    end

    specify '#reified_id 4' do
      species.update!(verbatim_author: '(Smith)')
      expect(species.reified_id).to eq(species.to_param)
    end

    specify '#reified_id with original_combination relationship' do
      species.update!(verbatim_author: 'Smith', original_genus: genus2)
      a = [species.id, Digest::MD5.hexdigest(species.cached_original_combination)].join('-')
      expect(species.reified_id).to eq(a)
    end

    specify '#reified_id with subgenus parent' do
      species.update!(parent: subgenus, original_genus: genus1)
      species.reload
      a = [species.id, Digest::MD5.hexdigest(species.cached_original_combination)].join('-')
      expect(species.reified_id).to eq(a)
    end
  end

  context 'combinations not in scope' do
    let!(:root1) { FactoryBot.create(:root_taxon_name) }
    let!(:family1) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root1) }
    let!(:family2) { Protonym.create!(name: 'Bidae', rank_class: Ranks.lookup(:iczn, :family), parent: root1) }
    let!(:genus1) { Protonym.create!(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: family1) }
    let!(:genus2) { Protonym.create!(name: 'Ogus', rank_class: Ranks.lookup(:iczn, :genus), parent: family2) }
    let!(:species1) { Protonym.create!(name: 'aus', rank_class: Ranks.lookup(:iczn, :species), parent: genus1) }
    let!(:species2) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus2) }

    let!(:c1) { Combination.create!(genus: genus1, species: species1) }
    let!(:c2) { Combination.create!(genus: genus2, species: species1) } # target!
    let!(:c3) { Combination.create!(genus: genus2, species: species2) } # out of scope red herring

    # TODO: Spec logger with debug:true
    #  before do
    #    Support::Debug::TaxonNames.puts_names(
    #      [root1, family1, family2, genus1, genus2, species1, species2, c1, c2]
    #    )
    #  end

    specify 'ensure combination is not in scope 1' do
      expect(genus1.descendants.to_a).to_not include(c1, c2, c3)
    end

    specify 'ensure combination is not in scope 2' do
      expect(genus2.descendants.to_a).to_not include(c1, c2)
    end

specify '#out_of_scope_combinations of genus1' do
      expect(genus1.out_of_scope_combinations).to contain_exactly(c2)
    end

specify '#out_of_scope_combinations of genus2' do
      expect(genus2.out_of_scope_combinations).to contain_exactly()
    end

specify '.out_of_scope_combinations of genus1' do
      expect(TaxonName.out_of_scope_combinations(genus1.id)).to contain_exactly(c2)
    end

specify '.out_of_scope_combinations of genus2' do
      expect(TaxonName.out_of_scope_combinations(genus2.id)).to contain_exactly()
    end

    specify '#out_of_scope_combinations 2' do
      expect(family1.out_of_scope_combinations).to contain_exactly(c2) # c1 is present because of parenthood
    end
  end

  context '.remove_authors' do
    specify 'preserves names without authors' do
      names = [' Aus', 'Aus bus ']
      rv = TaxonName.remove_authors(names)
      expect(rv).to contain_exactly('Aus', 'Aus bus')
    end

    specify 'removes authors' do
      names = ['Aus Double', 'Aus (Trouble 1984)']
      rv = TaxonName.remove_authors(names)
      expect(rv).to contain_exactly('Aus', 'Aus')
    end

    specify 'preserves "lines"' do
      names = [' ', 'Aus Fudge', '', 'Aus cicle']
      rv = TaxonName.remove_authors(names)
      expect(rv).to contain_exactly('', 'Aus', '', 'Aus cicle')
    end

    context 'subgenus' do
      specify 'uninomial' do
        rv = TaxonName.remove_authors(['Aus (Aus) Ketchup'])
        expect(rv).to eq (['Aus (Aus)'])
      end

      specify 'binonmial' do
        rv = TaxonName.remove_authors(['Conocephalus (Xenocerculus) tuyu Rubio & Braun, 2024'])
        expect(rv).to eq (['Conocephalus (Xenocerculus) tuyu'])
      end

      specify 'with subspecies' do
        rv = TaxonName.remove_authors(['Aus (Aus) aus subsp. aus Mustard 2025'])
        expect(rv).to eq (['Aus (Aus) aus subsp. aus'])
      end
    end
  end

  context 'concerns' do
    it_behaves_like 'data_attributes'
    it_behaves_like 'identifiable'
    it_behaves_like 'notable'
    it_behaves_like 'is_data'
  end

end
