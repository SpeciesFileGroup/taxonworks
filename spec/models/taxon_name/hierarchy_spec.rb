require 'rails_helper'

# Root, ancestors, descendants and closure_tree behaviour of TaxonName.
describe TaxonName, type: :model, group: [:nomenclature] do

  context 'root names' do

    let(:p) { Project.create(name: 'Taxon-name root test.', without_root_taxon_name: true) }

    let(:root1) { Protonym.create!(name: TaxonName::ROOT_NAME, rank_class: 'NomenclaturalRank') }
    let(:root2) { FactoryBot.build(:root_taxon_name) }

    specify 'roots can be created' do
      expect(root1.save!).to be_truthy
    end

    specify 'roots can be created in different projects' do
      root2.project_id = p.id
      expect(root2.save).to be_truthy
    end

    specify 'when name = ROOT_NAME no parent is allowed' do
      n = TaxonName.new(name: TaxonName::ROOT_NAME, parent: TaxonName.new)
      expect(n.valid?).to be_falsey
      expect(n.errors.has_key?(:parent)).to be_truthy
    end

    specify 'a second root in a given project is not allowed' do
      root1
      expect(root2.save).to be_falsey
      expect(root2.errors.include?(:name)).to be_truthy
    end
  end

  context 'with the iczn hierarchy' do
    include_context 'iczn hierarchy'

    # Hierarchy only, the names' original Sources are not needed
    let(:iczn_hierarchy_sources) { false }

    specify '#descendants_of' do
      subspecies # build down to subspecies
      expect(TaxonName.descendants_of(genus).to_a).to contain_exactly(subgenus, species, subspecies)
    end

    context '#ancestor_at_rank' do
      specify 'returns an ancestor at given rank' do
        expect(genus.ancestor_at_rank('family').name).to eq('Cicadellidae')
      end

      specify "returns nil when given rank and name's rank are the same" do
        expect(genus.ancestor_at_rank('genus')).to be_nil
      end

      specify "returns nil when given rank is lower than name's rank" do
        expect(genus.ancestor_at_rank('species')).to be_nil
      end

      specify 'returns nil when given rank is not present in the parent chain' do
        expect(genus.ancestor_at_rank('epifamily')).to be_nil
      end
    end
  end

  context 'scopes' do

    let(:root1) { FactoryBot.create(:root_taxon_name) }
    let(:klass) { Protonym.create!(name: 'Insecta', rank_class: Ranks.lookup(:iczn, :class), parent: root1) }
    let(:order) { Protonym.create!(name: 'Hemiptera', rank_class: Ranks.lookup(:iczn, :order), parent: klass) }
    let(:family) { Protonym.create!(name: 'Cicadellidae', rank_class: Ranks.lookup(:iczn, :family), parent: order) }
    let(:subfamily) { Protonym.create!(name: 'Typhlocybinae', rank_class: Ranks.lookup(:iczn, :subfamily), parent: family) }
    let(:tribe) { Protonym.create!(name: 'Erythroneurini', rank_class: Ranks.lookup(:iczn, :tribe), parent: subfamily) }
    let(:genus) { Protonym.create!(name: 'Erythroneura', rank_class: Ranks.lookup(:iczn, :genus), parent: tribe) }
    let(:subgenus) { Protonym.create!(name: 'Erythroneura', rank_class: Ranks.lookup(:iczn, :subgenus), parent: genus) }
    let(:species) { Protonym.create!(name: 'vitis', rank_class: Ranks.lookup(:iczn, :species), parent: subgenus) }

    before { species } # create the hierarchy

    context '.ancestors_and_descendants_of' do
      specify 'includes leaves to root, and target node' do
        expect(TaxonName.ancestors_and_descendants_of(genus).all.map(&:name)).to contain_exactly(
          *%w{Root Insecta Hemiptera Cicadellidae Typhlocybinae Erythroneurini Erythroneura Erythroneura vitis}
        )
      end

      # result is not ordered
      specify 'can be chained' do
        expect(TaxonName.ancestors_and_descendants_of(genus).where("name ILIKE 'E%'").all.map(&:name)).to contain_exactly(
          *%w{Erythroneurini Erythroneura Erythroneura}
        )
      end
    end

    context '.ancestors_of' do
      specify 'does not return target' do
        expect(TaxonName.ancestors_of(subfamily).pluck(:name)).to eq(
          %w{Root Insecta Hemiptera Cicadellidae}
        )
      end
    end

  end

  context 'methods from closure_tree' do
    context 'handle a simple hierarchy with closure_tree' do
      let!(:new_root) { FactoryBot.create(:root_taxon_name) }
      let!(:family1) { Protonym.create!(rank_class: Ranks.lookup(:iczn, 'family'), name: 'Aidae', parent: new_root) }
      let!(:genus1) { Protonym.create!(rank_class: Ranks.lookup(:iczn, 'genus'), name: 'Aus', parent: family1) }
      let!(:genus2) { Protonym.create!(rank_class: Ranks.lookup(:iczn, 'genus'), name: 'Bus', parent: family1) }
      let!(:species1) { Protonym.create!(rank_class: Ranks.lookup(:iczn, 'species'), name: 'aus', parent: genus1) }
      let!(:species2) { Protonym.create!(rank_class: Ranks.lookup(:iczn, 'species'), name: 'bus', parent: genus2) }

      specify 'root' do
        expect(species1.root).to eq(new_root)
      end

      specify 'ancestors' do
        expect(new_root.ancestors.size).to eq(0)
        expect(family1.ancestors.size).to eq(1)
        expect(family1.ancestors).to eq([new_root])
        expect(species1.ancestors.size).to eq(3)
      end

      specify 'parent' do
        expect(new_root.parent).to eq(nil)
        expect(family1.parent).to eq(new_root)
      end

      specify 'leaves' do
        new_root.reload
        expect(new_root.leaves.to_a).to contain_exactly(species1, species2) # doesn't test order
      end
    end
  end

  context 'children' do
    let(:root) { FactoryBot.create(:root_taxon_name) }

    context 'added in non alphabetical order' do
      let(:family_a) { Protonym.create(name: 'Aidae', parent: root, rank_class: Ranks.lookup(:iczn, 'family')) }
      let(:family_b) { Protonym.create(name: 'Bidae', parent: root, rank_class: Ranks.lookup(:iczn, 'family')) }
      let(:family_c) { Protonym.create(name: 'Cidae', parent: root, rank_class: Ranks.lookup(:iczn, 'family')) }
      let(:family_d) { Protonym.create(name: 'Didae', parent: root, rank_class: Ranks.lookup(:iczn, 'family')) }

      before {
        [family_a, family_c, family_b, family_d].each do |n|
          n.save
        end
      }

      specify 'all children are returned (unordered)' do
        expect(root.children.all.to_a).to contain_exactly(family_a, family_b, family_c, family_d)
      end

      specify 'injecting a name after save' do
        n = Protonym.create(name: 'Baidae', parent: root, rank_class: Ranks.lookup(:iczn, 'family'))
        expect(root.children.reload.all.to_a).to contain_exactly(family_a, n, family_b, family_c, family_d)
      end

      specify 'a renamed child is still returned' do
        family_a.name = 'Zidae'
        family_a.save!
        expect(root.children.reload.all.to_a).to contain_exactly(family_b, family_c, family_d, family_a)
      end
    end
  end

  context '.mrca' do
    let!(:genus)     { FactoryBot.create(:iczn_genus, parent: FactoryBot.create(:root_taxon_name)) }
    let!(:species_a) do
      FactoryBot.create(:iczn_species, parent: genus, name: 'aaa')
    end
    let!(:species_b) do
      FactoryBot.create(:iczn_species, parent: genus, name: 'bbb')
    end

    specify 'returns nil when the input set is empty' do
      expect(TaxonName.mrca([])).to be_nil
    end

    specify 'returns the single taxon when only one id is given' do
      expect(TaxonName.mrca([species_a.id])).to eq(species_a)
    end

    specify 'returns the genus when two sibling species share it' do
      expect(TaxonName.mrca([species_a.id, species_b.id])).to eq(genus)
    end

    specify 'returns the deeper of two shared ancestors' do
      subgenus = FactoryBot.create(:iczn_subgenus, parent: genus)
      s1 = FactoryBot.create(:iczn_species, parent: subgenus, name: 'ccc')
      s2 = FactoryBot.create(:iczn_species, parent: subgenus, name: 'ddd')
      expect(TaxonName.mrca([s1.id, s2.id])).to eq(subgenus)
    end
  end

  specify '#ancestors_through_parents (unsaved, recursion check)' do
    a = Protonym.new(name: 'foo')
    b = Protonym.new(name: 'bar', parent: a)
    c = Protonym.new(name: 'bar', parent: b)
    a.parent = c

    expect{b.ancestors_through_parents}.to raise_error TaxonWorks::Error
  end

  context 'Protonym scopes, with the iczn hierarchy' do
    include_context 'iczn hierarchy'

    # Hierarchy only, the names' original Sources are not needed
    let(:iczn_hierarchy_sources) { false }

    before { species } # root .. species

    specify 'Protonym.descendants_of' do
      expect(Protonym.descendants_of(Protonym.named('vitis').first).count).to eq(0)
      expect( Protonym.descendants_of(Protonym.named('Erythroneura').with_rank_class_including('GenusGroup::Genus').first).count).to eq(2)

    end

    specify 'Protonym.ancestors_of' do
      expect(Protonym.ancestors_of(Protonym.named('vitis').first).count).to eq(11)
      expect(Protonym.ancestors_of(Protonym.named('Cicadellidae').first).count).to eq(5)
      expect(Protonym.ancestors_of(Protonym.named('Cicadellidae').first).named('Arthropoda').count).to eq(1)
    end

  end
end
