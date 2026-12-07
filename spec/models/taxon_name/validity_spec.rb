require 'rails_helper'

# Valid names, invalidating relationships and classifications.
describe TaxonName, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  # Validity comes from relationships and classifications, not the names' original Sources
  let(:family) { FactoryBot.create(:iczn_family, parent: root, source: nil) }
  let(:genus) { FactoryBot.create(:iczn_genus, parent: family, source: nil) }

  context 'validity with/out classifications' do
    let!(:valid_genus) { Protonym.create(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }
    let!(:other_genus) { Protonym.create(name: 'Bus', rank_class: Ranks.lookup(:iczn, :genus), parent: family) }

      before {
        TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(subject_taxon_name: valid_genus, object_taxon_name: other_genus)
      }

    context 'without valid classification' do
      specify '#relationship_invalid?' do
        expect(valid_genus.relationship_invalid?).to be_truthy
      end

      specify '#classification_invalid_or_unavailable?' do
        expect(valid_genus.classification_invalid_or_unavailable?).to be_falsey
      end

      specify '#classification_valid?' do
        expect(valid_genus.classification_valid?).to be_falsey
      end

      specify '#unavailable_or_invalid?' do
        expect(valid_genus.unavailable_or_invalid?).to be_truthy
      end

      # ONLY #reload when you expect after_save to be examined (in our case cached value checks)
      context 'values set after_save' do
        before {
          valid_genus.reload
          other_genus.reload
        }

        specify '#is_valid?' do
          expect(valid_genus.is_valid?).to be_falsey
        end

        specify 'valid name is other' do
          expect(valid_genus.valid_taxon_name).to eq(other_genus)
        end
      end
    end

    context 'with valid classification' do
      before {
        TaxonNameClassification::Iczn::Available::Valid.create!(taxon_name: valid_genus)
      }

      specify '#relationship_invalid?' do
        expect(valid_genus.relationship_invalid?).to be_truthy
      end

      specify '#classification_invalid_or_unavailable?' do
        expect(valid_genus.classification_invalid_or_unavailable?).to be_falsey
      end

      specify '#classification_valid?' do
        expect(valid_genus.classification_valid?).to be_truthy
      end

      specify '#unavailable_or_invalid?' do
        expect(valid_genus.unavailable_or_invalid?).to be_falsey
      end

      context 'values set after_save' do
        before {
          valid_genus.reload
          other_genus.reload
        }

        specify '#is_valid?' do
          expect(valid_genus.is_valid?).to be_truthy
        end

        specify 'valid name is self' do
          expect(valid_genus.valid_taxon_name).to eq(valid_genus)
        end
      end
    end
  end

  specify 'get_valid_taxon_name' do
    g1 = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
    g2 = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
    g3 = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
    g4 = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
    s1 = FactoryBot.create(:valid_source_bibtex, title: 'article 1', year: 1900)
    s2 = FactoryBot.create(:valid_source_bibtex, title: 'article 2', year: 2000)
    expect(g1.get_valid_taxon_name).to eq(g1)
    r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: g1, object_taxon_name: g2, source: s1)
    r1.reload
    g1.save
    g1.reload
    expect(g1.get_valid_taxon_name).to eq(g2)
    r2 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: g2, object_taxon_name: g3, source: s1)
    r2.reload
    g2.save
    g2.reload
    g1.save
    g1.reload
    expect(g1.get_valid_taxon_name).to eq(g3)
    r3 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: g2, object_taxon_name: g4, source: s2)
    r3.reload
    g2.save
    g2.reload
    g1.save
    g1.reload
    expect(g1.get_valid_taxon_name).to eq(g4)
    expect(g4.list_of_invalid_taxon_names.sort_by { |n| n.id }).to eq([g1, g2])
  end

  context 'list of invalid taxon names, year priority' do
    let!(:a) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
    let!(:b) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
    let!(:c) { FactoryBot.create(:relationship_genus, name: 'Cus', parent: family) }
    let!(:d) { FactoryBot.create(:relationship_genus, name: 'Dus', parent: family) }
    let!(:e) { FactoryBot.create(:relationship_genus, name: 'Eus', parent: family) }
    let!(:f) { FactoryBot.create(:relationship_genus, name: 'Fus', parent: family) }
    let!(:g) { FactoryBot.create(:relationship_genus, name: 'Gus', parent: family) }
    let!(:h) { FactoryBot.create(:relationship_genus, name: 'Hus', parent: family) }
    let!(:i) { FactoryBot.create(:relationship_genus, name: 'Ius', parent: family) }
    let!(:s1) { FactoryBot.create(:valid_source_bibtex, title: 'article 1', year: 1900) }
    let!(:s2) { FactoryBot.create(:valid_source_bibtex, title: 'article 2', year: 1950) }
    let!(:s3) { FactoryBot.create(:valid_source_bibtex, title: 'article 3', year: 1960) }
    let!(:s4) { FactoryBot.create(:valid_source_bibtex, title: 'article 4', year: 2000) }
    let!(:s5) { FactoryBot.create(:valid_source_bibtex, title: 'article 5', year: 2010) }

    before do
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: d, object_taxon_name: a, source: s1)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: d, object_taxon_name: b, source: s1)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: d, object_taxon_name: c, source: s5)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: e, object_taxon_name: b, source: s1)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: e, object_taxon_name: c, source: s4)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: e, object_taxon_name: f, source: s2)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: f, object_taxon_name: e, source: s3)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: g, object_taxon_name: d, source: s4)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: h, object_taxon_name: e)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: i, object_taxon_name: e, source: s2)
      TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: i, object_taxon_name: f, source: s3)
    end

    def invalid_names(taxon_name)
      taxon_name.list_of_invalid_taxon_names.sort_by { |n| n.id }
    end

    specify 'the senior valid name lists every synonym' do
      expect(invalid_names(c)).to eq([d, e, f, g, h, i])
    end

    specify 'names that are only objects of younger synonymies list none' do
      expect(invalid_names(a)).to eq([])
      expect(invalid_names(b)).to eq([])
    end

    specify 'synonyms list their own synonyms' do
      expect(invalid_names(d)).to eq([g])
      expect(invalid_names(e)).to eq([f, h, i])
      expect(invalid_names(f)).to eq([i])
    end

    specify 'names without synonyms list none' do
      expect(invalid_names(g)).to eq([])
      expect(invalid_names(h)).to eq([])
      expect(invalid_names(i)).to eq([])
    end

    specify 'names not invalidated by the youngest relationship are their own valid name' do
      expect(a.get_valid_taxon_name).to eq(a)
      expect(b.get_valid_taxon_name).to eq(b)
      expect(c.get_valid_taxon_name).to eq(c)
    end

    specify 'direct synonyms resolve to the senior valid name' do
      expect(d.get_valid_taxon_name).to eq(c)
      expect(e.get_valid_taxon_name).to eq(c)
      expect(f.get_valid_taxon_name).to eq(c)
    end

    specify 'synonyms of synonyms resolve to the senior valid name' do
      expect(g.get_valid_taxon_name).to eq(c)
      expect(h.get_valid_taxon_name).to eq(c)
      expect(i.get_valid_taxon_name).to eq(c)
    end
  end

  context 'invalid taxon_names with reverse relationship' do
    let!(:a)  { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
    let!(:b)  { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
    let!(:s)  { TaxonNameClassification::Iczn::Available::Valid.create(taxon_name: a) }
    let!(:r1) { TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: a, object_taxon_name: b) }
    let!(:r2) { TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: b, object_taxon_name: a) }

    specify 'for subject' do
      expect(a.list_of_invalid_taxon_names.sort_by { |n| n.id }).to eq([b])
      expect(a.get_valid_taxon_name).to eq(a)
    end

    specify 'for object' do
      expect(b.list_of_invalid_taxon_names.sort_by { |n| n.id }).to eq([])
      expect(b.get_valid_taxon_name).to eq(a)
    end
  end

  context 'soft validation of relationships' do

    specify 'invalid parent' do
      g = Protonym.create(rank_class: Ranks.lookup(:iczn, :genus), name: 'Aus', parent: family)
      s = Protonym.create(rank_class: Ranks.lookup(:iczn, :species), name: 'vitata', parent: g)

      r1 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: g, object_taxon_name: genus, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym')
      c1 = FactoryBot.create(:taxon_name_classification, taxon_name: g, type: 'TaxonNameClassification::Iczn::Unavailable::NomenNudum')
      s.soft_validate(only_sets: :parent_is_valid_name)
      g.soft_validate(only_sets: :parent_is_valid_name)
      expect(s.soft_validations.messages_on(:parent_id).count).to eq(1)

      expect(g.soft_validations.messages_on(:base).count).to eq(1)

      s.fix_soft_validations
      s.soft_validate(only_sets: :parent_is_valid_name)
      expect(s.soft_validations.messages_on(:parent_id).empty?).to be_truthy
    end

    specify 'conflicting synonyms: reverse relationships' do
      a  = FactoryBot.create(:relationship_genus, name: 'Aus', parent: family)
      b  = FactoryBot.create(:relationship_genus, name: 'Bus', parent: family)
      r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: a, object_taxon_name: b)
      r2 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: b, object_taxon_name: a)
      a.soft_validate(only_sets: :not_synonym_of_self)
      expect(a.soft_validations.messages_on(:base).count).to eq(1)
      s = TaxonNameClassification::Iczn::Available::Valid.create(taxon_name: a)
      a.soft_validate(only_sets: :not_synonym_of_self)
      expect(a.soft_validations.messages_on(:base).count).to eq(0)
    end

    specify 'conflicting synonyms: same nomenclatural priority' do
      a  = FactoryBot.create(:relationship_genus, name: 'Aus', parent: family)
      b  = FactoryBot.create(:relationship_genus, name: 'Bus', parent: family)
      c  = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
      s1 = FactoryBot.create(:valid_source_bibtex, title: 'article 1', year: 1900)

      r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: a, object_taxon_name: b)
      r2 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create(subject_taxon_name: a, object_taxon_name: c)

      a.soft_validate(only_sets: :two_unresolved_alternative_synonyms)
      expect(a.soft_validations.messages_on(:base).count).to eq(1)
      r1.source = s1
      r1.save

      a.reload
      a.soft_validate(only_sets: :two_unresolved_alternative_synonyms)
      expect(a.soft_validations.messages_on(:base).count).to eq(0)
    end

  end

  context 'without a store' do

    let(:root) { FactoryBot.create(:root_taxon_name) }
    let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
    let(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
    let(:species2) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
    let(:species3) { Protonym.create!(name: 'dus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }

    let(:source1) { Source::Bibtex.create!(bibtex_type: 'article', title: 'T', author: 'Smith, J.', year: 1901) }
    let(:source2) { Source::Bibtex.create!(bibtex_type: 'article', title: 'U', author: 'Smith, J.', year: 1950) }

    context 'with invalidating relationships' do
      let!(:r1) { TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species, object_taxon_name: species2) }
      let!(:r2) { TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species, object_taxon_name: species3) }

      before do
        Citation.create!(citation_object: r1, source: source1)
        Citation.create!(citation_object: r2, source: source2)
      end

      specify '#first_possible_invalid_taxan_name_relationship is the youngest' do
        expect(TaxonName.find(species.id).first_possible_invalid_taxan_name_relationship).to eq(r2)
      end

      specify '#first_possible_invalid_taxan_name_relationship, one query' do
        t = TaxonName.find(species.id)
        expect(SqlQueryCounter.count { t.first_possible_invalid_taxan_name_relationship }[:total]).to eq(1)
      end

      specify '#relationship_invalid?, one query' do
        t = TaxonName.find(species.id)
        expect(SqlQueryCounter.count { t.relationship_invalid? }[:total]).to eq(1)
      end
    end

    specify '#relationship_invalid? refreshes a loaded association' do
      t = TaxonName.find(species.id)
      t.taxon_name_relationships.load
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: species, object_taxon_name: species2)
      t.relationship_invalid?
      expect(t.taxon_name_relationships.size).to eq(1)
    end

  end

end
