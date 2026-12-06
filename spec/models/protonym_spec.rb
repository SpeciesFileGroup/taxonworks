require 'rails_helper'

describe Protonym, type: :model, group: [:nomenclature, :protonym] do
  include_context 'iczn hierarchy'

  let(:protonym) { Protonym.new }

  context 'validation' do

    specify '#verbatim_author without digits' do
      protonym.verbatim_author = 'Smith, 1920'
      protonym.valid?
      expect(protonym.errors.messages[:verbatim_author]).to_not be_empty
    end

    specify '#verbatim_author parens 1' do
      protonym.verbatim_author = '(Smith)'
      protonym.valid?
      expect(protonym.errors.messages[:verbatim_author]).to be_empty
    end

    specify '#verbatim_author parens 2' do
      protonym.verbatim_author = '(Smith'
      protonym.valid?
      expect(protonym.errors.messages[:verbatim_author]).to_not be_empty
    end

    specify '#verbatim_author parens 3' do
      protonym.verbatim_author = 'Smith)'
      protonym.valid?
      expect(protonym.errors.messages[:verbatim_author]).to_not be_empty
    end

    specify '#verbatim_author parens 4' do
      protonym.verbatim_author = 'Smi)th'
      protonym.valid?
      expect(protonym.errors.messages[:verbatim_author]).to_not be_empty
    end

    context '#rank_class' do
      specify 'is valid when a NomenclaturalRank subclass' do
        protonym.rank_class = Ranks.lookup(:iczn, 'order')
        protonym.name = 'Aaa'
        protonym.valid?
        expect(protonym.errors.include?(:rank_class)).to be_falsey
      end

      specify 'is invalid when not a NomenclaturalRank subclass' do
        protonym.rank_class = 'foo'
        protonym.valid?
        expect(protonym.errors.include?(:rank_class)).to be_truthy
      end

      specify 'parent rank is higher' do
        protonym.update(rank_class: Ranks.lookup(:iczn, :genus), name: 'Aus')
        a = Protonym.create!(name: 'zus', rank_class: Ranks.lookup(:iczn, :species), parent: root)
        protonym.parent = a
        protonym.valid?
        expect(protonym.errors.include?(:parent_id)).to be_truthy
      end

      specify 'child rank is lower' do
        phylum # a child of kingdom
        kingdom.rank_class = Ranks.lookup(:iczn, 'subphylum')
        kingdom.valid?
        expect(kingdom.errors.include?(:rank_class)).to be_truthy
      end

      specify 'a parent from different project' do
        t = kingdom
        t.valid?
        expect(t.errors.include?(:project_id)).to be_falsey
        t.project_id = 1000
        t.valid?
        expect(t.errors.include?(:project_id)).to be_truthy
      end

      specify 'parent in different code' do
        family = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root)
        genus = Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family)
        genus.valid?
        expect(genus.errors.include?(:rank_class)).to be_falsey
        genus.rank_class = Ranks.lookup(:icn, 'genus')
        genus.valid?
        expect(genus.errors.include?(:rank_class)).to be_truthy
      end

    end

    specify 'name' do
        protonym.valid?
        expect(protonym.errors.include?(:name)).to be_truthy
    end

    context 'latinization requires' do
      let(:error_message) {  'Name must be latinized, no digits or spaces allowed' }
      specify 'no digits are present at end' do
        protonym.name = 'aus1'
        protonym.valid?
        expect(protonym.errors.messages[:name]).to include(error_message)
      end

      specify 'no digits are present at start' do
        protonym.name = '1bus'
        protonym.valid?
        expect(protonym.errors.messages[:name]).to include(error_message)
      end

      specify 'no digits are present in middle' do
        protonym.name = 'au1s'
        protonym.valid?
        expect(protonym.errors.messages[:name]).to include(error_message)
      end

      specify 'no spaces are present' do
        protonym.name = 'ab us'
        protonym.valid?
        expect(protonym.errors.messages[:name]).to include(error_message)
      end
    end
  end

  context 'latinization' do
    let(:invalid_spelling) { Protonym.new(name: '1234', rank_class: Ranks.lookup(:iczn, 'genus'), parent: root) }
    context 'with invalid spelling' do

      specify 'does not #have_latinized_exceptions?' do
        expect(invalid_spelling.has_latinized_exceptions?).to be_falsey
      end

      specify 'is not #is_latin?' do
        expect(invalid_spelling.is_latin?).to be_falsey
      end

      specify '#have_latinized_exceptions?' do
        invalid_spelling.taxon_name_classifications << EXCEPTED_FORM_TAXON_NAME_CLASSIFICATIONS.first.constantize.new
        invalid_spelling.save
        expect(invalid_spelling.has_latinized_exceptions?).to be_truthy
      end

      context 'when rank ICZN family' do
        let(:family) { Protonym.new(name: 'Fooidae', rank_class: Ranks.lookup(:iczn, 'family'), parent: root) }
        specify "is validly_published when ending in '-idae'" do
          family.valid?
          expect(family.errors.include?(:name)).to be_falsey
        end

        specify "is invalidly_published when not ending in '-idae'" do
          t = Protonym.new(name: 'Aus', rank_class: Ranks.lookup(:iczn, 'family'))
          t.valid?
          expect(t.errors.include?(:name)).to be_truthy
        end
        specify "is validly_published when it is family group name form" do
          t1 = Protonym.create(name: 'Aidae', rank_class: Ranks.lookup(:iczn, 'family'), parent: root)
          t = Protonym.new(name: 'Aus', rank_class: Ranks.lookup(:iczn, 'family'), parent: root)
          t2 = t.taxon_name_relationships.new(object_taxon_name: t1, type: 'TaxonNameRelationship::Iczn::Invalidating::Usage::FamilyGroupNameForm')
          t.valid?
          expect(t.errors.include?(:name)).to be_falsey
        end


        specify 'is invalidly_published when not capitalized' do
          protonym.name       = 'fooidae'
          protonym.rank_class = Ranks.lookup(:iczn, 'family')
          protonym.valid?
          expect(protonym.errors.include?(:name)).to be_truthy
        end

        specify 'species name starting with upper case' do
          protonym.name       = 'Aus'
          protonym.rank_class = Ranks.lookup(:iczn, 'species')
          protonym.valid?
          expect(protonym.errors.include?(:name)).to be_truthy
        end
      end

      context 'when rank ICN family' do
        specify "is validly_published when ending in '-aceae'" do
          protonym.name = 'Aaceae'
          protonym.rank_class = Ranks.lookup(:icn, 'family')
          protonym.valid?
          expect(protonym.errors.include?(:name)).to be_falsey
        end
        specify "is invalidly_published when not ending in '-aceae'" do
          protonym.name = 'Aus'
          protonym.rank_class = Ranks.lookup(:icn, 'family')
          protonym.valid?
          expect(protonym.errors.include?(:name)).to be_truthy
        end
      end
    end

    context 'with valid spelling' do
      before { invalid_spelling.name = 'Aus' }

      specify 'does not #have_latinized_exceptions?' do
        expect(invalid_spelling.has_latinized_exceptions?).to be_falsey
      end

      specify '#is_latin?' do
        expect(invalid_spelling.is_latin?).to be_truthy
      end
    end
  end

  context 'parallel creation of OTUs' do
    let(:p) {Protonym.new(parent: order , name: 'Aus', rank_class: Ranks.lookup(:iczn, 'genus')) }

    specify '#also_create_otu with new creates an otu after_create' do
      expect(Otu.count).to eq(0)
      p.also_create_otu = true
      p.save!
      expect(Otu.first.taxon_name_id).to eq(p.id)
    end

    specify '#also_create_otu does not create on save' do
      p.save!
      p.also_create_otu = true
      p.save!
      expect(Otu.count).to eq(0)
    end
  end

  context 'nominotypical detection' do
    let(:g1) { Protonym.create!(name: 'Aus', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }
    let(:g2) { Protonym.create!(name: 'Aus', parent: g1, rank_class: Ranks.lookup(:iczn, :subgenus)) }

    let(:s1) { Protonym.create!(name: 'aus', parent: root, rank_class: Ranks.lookup(:iczn, :species)) }
    let(:s2) { Protonym.create!(name: 'aus', parent: s1, rank_class: Ranks.lookup(:iczn, :subspecies)) }

    specify '#nominotypical_sub_of? 1' do
      expect(g1.nominotypical_sub_of?(g2)).to be_falsey
    end

    specify '#nominotypical_sub_of? 2' do
      expect(g2.nominotypical_sub_of?(g1)).to be_truthy
    end

    specify '#nominotypical_sub_of? 3' do
      expect(s1.nominotypical_sub_of?(s2)).to be_falsey
    end

    specify '#nominotypical_sub_of? 4' do
      expect(s2.nominotypical_sub_of?(s1)).to be_truthy
    end

    specify '#nominotypical_sub_of? a differently named child is not' do
      s3 = Protonym.create!(
        name: 'bus', parent: s1, rank_class: Ranks.lookup(:iczn, :subspecies)
      )
      expect(s3.nominotypical_sub_of?(s1)).to be_falsey
    end
  end

  context 'citation' do
    let!(:g1) { Protonym.create!(name: 'Aus', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }

    context 'original citation via nested attributes' do
      let!(:c) { Citation.create(citation_object: g1, source: s, is_original: true) }
      let(:s) { FactoryBot.create(:valid_source_bibtex) }
      specify 'destroying original citation as nested attributes' do
        expect( g1.reload.origin_citation.nil?).to be_falsey
        expect( g1.update!(origin_citation_attributes: {id: c.id, _destroy: true} ) ).to be_truthy
        expect( g1.reload.origin_citation.nil?).to be_truthy
      end
    end

    context 'verbatim references' do
      let(:v) { FactoryBot.create(:valid_source_verbatim) }
      specify 'are not allowed via nested attributes' do
        expect(g1.update(origin_citation_attributes: { source_id: v.id })).to be_falsey
      end
    end
  end

  # TODO: Move to Utilities::Nomenclature specs
  context 'predict three name forms' do
    use_cases = {
        'albus'      => 'albus|alba|album',
        'alba'       => 'albus|alba|album',
        'album'      => 'albus|alba|album',
        'niger'      => 'niger|nigra|nigrum',
        'nigra'      => 'niger|nigra|nigrum',
        'nigrum'     => 'niger|nigra|nigrum',
        'viridis'    => 'viridis|viridis|viride',
        'viride'     => 'viridis|viridis|viride',
        'major'      => 'major|major|majus',
        'majus'      => 'major|major|majus',
        'minor'      => 'minor|minor|minus',
        'minus'      => 'minor|minor|minus',
        'bicolor'    => 'bicolor|bicolor|bicolor',
        'bicoloris'  => 'bicoloris|bicoloris|bicoloris',
        'acris'      => 'acer|acris|acre',
        'acre'       => 'acer|acris|acre',
        'cefera'     => 'cefer|cefera|ceferum',
        'ceferum'    => 'cefer|cefera|ceferum',
        'cegera'     => 'ceger|cegera|cegerum',
        'cegerum'    => 'ceger|cegera|cegerum',
        'glaber'     => 'glaber|glabra|glabrum',
        'glabra'     => 'glaber|glabra|glabrum',
        'glabrum'    => 'glaber|glabra|glabrum',
        'lorifer'    => 'lorifer|lorifera|loriferum',
        'albiger'    => 'albiger|albigera|albigerum',
        'ater'       => 'ater|atra|atrum',
        'atra'       => 'ater|atra|atrum',
        'atrum'      => 'ater|atra|atrum',
        'pedestris'  => 'pedestris|pedestris|pedestre',
        'mirus'      => 'mirus|mira|mirum',
        'mira'       => 'mirus|mira|mirum',
        'mirum'      => 'mirus|mira|mirum',
        'integer'    => 'integer|integra|integrum',
        'integra'    => 'integer|integra|integrum',
        'integrum'   => 'integer|integra|integrum',
        'asper'      => 'asper|aspera|asperum',
        'aspera'     => 'asper|aspera|asperum',
        'asperum'    => 'asper|aspera|asperum',
        'vetus'      => 'vetus|vetus|vetus',
        'nigerrimus' => 'nigerrimus|nigerrima|nigerrimum',
        'nigerrima' => 'nigerrimus|nigerrima|nigerrimum',
        'nigerrimum' => 'nigerrimus|nigerrima|nigerrimum',
    }

    use_cases.each_with_index { |(name, result), i|
      specify "case #{i + 1}: '#{name}' should yield #{result}" do
        t = FactoryBot.build(:relationship_species, name: name, parent: nil)
        forms = Utilities::Nomenclature.predict_three_forms(t.name)
        u = forms[:masculine_name].to_s + '|' +
            forms[:feminine_name].to_s + '|' +
            forms[:neuter_name].to_s
        expect(u).to eq(result)
      end
    }
  end

  context '.batch_update' do
    specify '(sync)' do
      root = Protonym.where(parent_id: nil, project_id: Current.project_id).first || FactoryBot.create(:root_taxon_name)
      order1 = Protonym.create!(name: 'Batchsyncorder', rank_class: Ranks.lookup(:iczn, :order), parent: root)
      genus1 = Protonym.create!(name: 'Aussyncbatch', rank_class: Ranks.lookup(:iczn, :genus), parent: order1)
      genus2 = Protonym.create!(name: 'Bussyncbatch', rank_class: Ranks.lookup(:iczn, :genus), parent: order1)

      t1 = Protonym.create!(name: 'aussync', rank_class: Ranks.lookup(:iczn, :species), parent: genus1)
      t2 = Protonym.create!(name: 'bussync', rank_class: Ranks.lookup(:iczn, :species), parent: genus1)

      q = ::Queries::TaxonName::Filter.new({taxon_name_id: [t1.id, t2.id]})

      params = {
        async_cutoff: 3,
        taxon_name: { parent_id: genus2.id }
      }.merge(taxon_name_query: q.params)

      response = Protonym.batch_update(params).to_json

      expect(response[:updated]).to include(t1.id, t2.id)
      expect(response[:not_updated]).to eq([])
      expect(t1.reload.parent).to eq genus2
      expect(t2.reload.parent).to eq genus2
    end

    specify '(async)' do
      root = Protonym.where(parent_id: nil, project_id: Current.project_id).first || FactoryBot.create(:root_taxon_name)
      order1 = Protonym.create!(name: 'Batchasyncorder', rank_class: Ranks.lookup(:iczn, :order), parent: root)
      genus1 = Protonym.create!(name: 'Ausasyncbatch', rank_class: Ranks.lookup(:iczn, :genus), parent: order1)
      genus2 = Protonym.create!(name: 'Busasyncbatch', rank_class: Ranks.lookup(:iczn, :genus), parent: order1)

      t1 = Protonym.create!(name: 'ausasync', rank_class: Ranks.lookup(:iczn, :species), parent: genus1)
      t2 = Protonym.create!(name: 'busasync', rank_class: Ranks.lookup(:iczn, :species), parent: genus1)

      q = ::Queries::TaxonName::Filter.new({taxon_name_id: [t1.id, t2.id]})

      params = {
        async_cutoff: 1,
        taxon_name: { parent_id: genus2.id },
        user_id: Current.user_id,
        project_id: Current.project_id
      }.merge(taxon_name_query: q.params)

      response = Protonym.batch_update(params).to_json

      sleep(2) # jobs trigger in 1 second
      Delayed::Worker.new.work_off

      expect(response[:total_attempted]).to eq(2)
      expect(response[:async]).to eq(true)
      expect(t1.reload.parent).to eq genus2
      expect(t2.reload.parent).to eq genus2
    end
  end

  context 'nominotypical parent' do
    let(:genus) { Protonym.create!(name: 'Erythroneura', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
    let(:species) { Protonym.create!(name: 'vitis', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }

    specify 'a nominotypical subspecies can not move to another species' do

      sp = Protonym.create(rank_class: Ranks.lookup(:iczn, :species), name: 'aaa', parent: genus)
      subsp = Protonym.create(rank_class: Ranks.lookup(:iczn, :subspecies), name: 'aaa', parent: sp)
      subsp.parent = species
      subsp.valid?
      expect(subsp.errors.include?(:parent_id)).to be_truthy

    end
  end

  context 'creation' do

    let!(:root) { Protonym.create!(name: 'Root', rank_class: 'NomenclaturalRank', parent_id: nil) }

    let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent_id: root.id) }

    let(:params) {
      {
        'name' => 'Test',
        'parent_id' => family.id,
        'rank_class' => 'NomenclaturalRank::Iczn::GenusGroup::Genus'
      }
    }

    specify 'family name only require rank and parent' do
      expect(Protonym.create!(name: 'Aidae', parent: root, rank_class: Ranks.lookup(:iczn, :family))).to be_truthy
    end

    specify 'genus names only require rank and parent' do
      expect(Protonym.create!(name: 'Test', parent: family, rank_class: Ranks.lookup(:iczn, :genus))).to be_truthy
    end

    specify 'genus names only require rank and parent_id' do
      expect(Protonym.create!(name: 'Test', parent_id: family.id, rank_class: Ranks.lookup(:iczn, :genus))).to be_truthy
    end

    specify 'by params' do
      expect(Protonym.create!(params)).to be_truthy
    end

  end

  context 'changing rank' do

    let!(:root) { FactoryBot.create(:root_taxon_name) }
    let!(:family) { Protonym.create!(name: 'Treeidae', parent: root, rank_class: Ranks.lookup(:iczn, :family)) }
    let!(:genus) { Protonym.create!(name: 'Treeini', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }

    specify 'can change rank from genus to tribe' do
      expect(genus.update(rank_class: Ranks.lookup(:iczn, :tribe))).to be_truthy
    end

  end

  context 'with Roles attributes and purposefully invalid name (name is not capitalized for genus group rank' do
    # when models/role.rb has 
    # belongs_to :role_object, polymorphic: :true, validate: true
    # then this test fails, removing the validate: true lets it pass
    let(:p) {
      Protonym.new({
        parent: root,
        verbatim_name: 'complanulus',
        name: 'complanulus',
        year_of_publication: '1853',
        rank_class: Ranks.lookup('iczn'.to_sym, 'infragenus'),
        verbatim_author: 'Mannerheim',
        taxon_name_authors_attributes: [{
          last_name: 'Mannerheim',
          first_name: '',
          suffix: 'suffix'
        }]
      })
    }

    specify 'name does not save' do
      expect(p.save).to be_falsey
    end

    specify 'name saves after NotLatin' do
      p.taxon_name_classifications.build(type: 'TaxonNameClassification::Iczn::Unavailable::NotLatin')
      expect(p.save!).to be_truthy
    end
  end
end
