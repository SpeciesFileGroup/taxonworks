require 'rails_helper'

describe 'TaxonName - cached', type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }

  context 'missing elements of a name' do
    let(:genus) { Protonym.create(name: 'Erasmoneura', rank_class: Ranks.lookup(:iczn, 'genus'), parent: root) }
    let(:original_genus) { Protonym.create(name: 'Bus', rank_class: Ranks.lookup(:iczn, 'genus'), parent: root) }
    let!(:species) { Protonym.create!(
      name: 'vulnerata',
      rank_class: Ranks.lookup(:iczn, 'species'),
      parent: genus,
      original_genus:,
      verbatim_author: 'Fitch & Say',
      year_of_publication: 1800) }

    specify 'NOT SPECIFIED 1' do
      species.update!(parent: root, original_genus: nil)
      expect(species.cached).to eq('[GENUS NOT SPECIFIED] vulnerata')
    end
  end

  context 'when #no_cached = true then NO_CACHED_MESSAGE is used with' do
    let(:n) {Protonym.create(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root, no_cached: true) }

    specify '#cached' do
      expect(n.cached).to eq(TaxonName::NO_CACHED_MESSAGE)
    end

    specify '#cached_author_year' do
      expect(n.cached_author_year).to eq(TaxonName::NO_CACHED_MESSAGE)
    end

    specify '#cached_classified_as' do
      expect(n.cached_classified_as).to eq(TaxonName::NO_CACHED_MESSAGE)
    end

    specify '#cached_html' do
      expect(n.cached_html).to eq(TaxonName::NO_CACHED_MESSAGE)
    end
  end

  context 'after save' do

    context 'everything empty' do
      specify 'nothing there but root' do
        expect(TaxonName.all.count).to eq(0)
      end
    end

    context 'Candidatus' do
      let(:icnp_genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:icnp, :genus), parent: root) }
      let(:icnp_species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:icnp, :species), parent: icnp_genus) }

      before { TaxonNameClassification::Icnp::EffectivelyPublished::ValidlyPublished::Legitimate::Candidatus.create!(taxon_name: icnp_species) }

      specify '#cached_html' do
        expect(icnp_species.cached_html).to eq('"<i>Candidatus</i> Aus bus"')
      end

      specify 'cached' do
        expect(icnp_species.cached).to eq('Aus bus')
      end
    end

    context 'hybrid' do
      let(:hybrid_genus) { Protonym.create(name: 'Aus', rank_class: Ranks.lookup(:icn, :genus), parent: root) }
      let(:hybrid_species) { Protonym.create(name: 'aaa', rank_class: Ranks.lookup(:icn, :species), parent: hybrid_genus) }

      before { TaxonNameClassification::Icn::Hybrid.create!(taxon_name: hybrid_species) }

      specify '#cached_html' do
        expect(hybrid_species.cached_html).to eq('<i>Aus</i> ×<i>aaa</i>')
      end

      specify '#cached' do
        expect(hybrid_species.cached).to eq('Aus aaa')
      end
    end

    context 'clean slate' do
      # !! These must be created to cascade descendant cached values in before
      let!(:family) { FactoryBot.create(:relationship_family, name: 'Cicadidae', verbatim_name: 'Cicadaria') }
      let!(:genus1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
      let!(:genus2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
      let!(:species) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus1, verbatim_author: 'Linnaeus', year_of_publication: 1758) }
      let!(:subspecies) { Protonym.create(name: 'aus', rank_class: Ranks.lookup(:iczn, :subspecies), parent: species) }
      let(:t) {species.created_at}

      specify '#not binominal' do
        genus1.taxon_name_classifications.create!(type: 'TaxonNameClassification::Iczn::Unavailable::NonBinominal')
        species.taxon_name_classifications.create!(type: 'TaxonNameClassification::Iczn::Unavailable::NonBinominal')
        species.update( original_species: species)
        genus1.update( original_genus: genus1)

        expect(species.cached_original_combination).to eq('aus')
        expect(species.cached).to eq('Aus aus')

        expect(genus1.cached_original_combination).to eq('Aus')
        expect(genus1.cached).to eq('Aus')
      end

      context '#cached for subspecies with gender change' do
        before do
          genus1.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::Gender::Feminine')
          species.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::PartOfSpeech::Adjective')
          subspecies.taxon_name_classifications.create!(type: 'TaxonNameClassification::Latinized::PartOfSpeech::Adjective')

          species.update!(
            masculine_name: 'aus',
            feminine_name: 'aa',
            neuter_name: 'aum',
            verbatim_name: 'aum'
          )

          subspecies.update!(
            name: 'bus',
            masculine_name: 'bus',
            feminine_name: 'ba',
            neuter_name: 'bum',
            original_genus: genus1,
            original_species: species,
            original_subspecies: subspecies
          )
        end

        specify '#cached' do
          expect(subspecies.reload.cached).to eq('Aus aa ba')
        end

        specify '#cached_original_combination' do
          expect(subspecies.cached_original_combination).to eq('Aus aa bus')
        end
      end

      context 'original combination referencing two subpecies' do
        let(:subspecies2) { Protonym.create(name: 'gus', rank_class: Ranks.lookup(:iczn, :subspecies), parent: species) }
        before do
          subspecies.update(
            name: 'zus',
            original_genus: genus1,
            original_species: subspecies2,
            original_form: subspecies,
          )
        end

        specify '#cached_original_combiantion' do
          expect(subspecies.cached_original_combination).to eq('Aus gus f. zus')
        end
      end

      specify '#cached for subspecies' do
        genus2.update!(parent: genus1, rank_class: Ranks.lookup(:iczn, :subgenus))
        species.update!(parent: genus2)
        expect(subspecies.reload.cached_html).to eq('<i>Aus</i> (<i>Bus</i>) <i>aus aus</i>')
      end

      context 'basic use' do
        let!(:sp) { FactoryBot.create(:relationship_species, parent: FactoryBot.create(:relationship_genus, parent: family)) }

        specify '#cached_html' do
          expect(sp.cached_html).to eq('<i>Erythroneura vitis</i>')
        end

        specify 'can be found' do
          expect(TaxonName.where(cached_html: '<i>Erythroneura vitis</i>').count).to eq(1)
        end
      end

      context 'fossil' do
        specify '#cached_html' do
          TaxonNameClassification::Iczn::Fossil.create!(taxon_name: species)
          expect(species.cached_html).to eq('† <i>Aus aus</i>')
        end
      end

      context 'above genus group' do
        specify '#cached' do
          expect(family.cached).to eq(family.name) # When verbatim_name is present we still use name?
        end

        specify '#cached_html' do
          expect(family.cached_html).to eq(family.name)
        end

        specify '#cached_original_combiantion' do
          expect(family.cached_original_combination).to eq('Cicadaria')
        end

        specify '#cached_original_combiantion_html' do
          expect(family.cached_original_combination_html).to eq('Cicadaria')
        end
      end

      context '#combination_verbatim_name' do
        let(:c) {Combination.create(genus: genus1, species:, verbatim_name: 'Aa aa')}

        specify 'over-rides #cached when provided' do
          expect(c.cached).to eq('Aa aa')
        end
      end

      context '#set_cached_names_for_dependants_and_self' do

        context 'species methods' do
          before {
            species.update(original_genus: genus2, source_classified_as: family)
          }

          specify '#cached' do
            expect(species.cached).to eq('Aus aus')
          end

          specify '#cached_author_year' do
            expect(species.cached_author_year).to eq('(Linnaeus, 1758)')
          end

          specify '#cached_classified_as' do
            expect(species.cached_classified_as).to eq('(as Cicadidae)')
          end

          specify '#cached_html' do
            expect(species.cached_html).to eq('<i>Aus aus</i>')
          end

          specify '#cached_original_combination_html' do
            expect(species.cached_original_combination_html).to eq('<i>Bus aus</i>')
          end

          specify '#cached_original_combination' do
            expect(species.cached_original_combination).to eq('Bus aus')
          end

          specify '#cached_misspelling' do
            expect(species.cached_misspelling).to eq(nil)
          end

          context 'changing the genus (parent) name' do
            before do
              genus1.update(name: 'Cus')
              species.reload
            end

            specify 'genus #cached' do
              expect(genus1.cached).to eq('Cus')
            end

            specify 'species #cached' do
              expect(species.cached).to eq('Cus aus')
            end

            specify '#cached_html' do
              expect(species.cached_html).to eq('<i>Cus aus</i>')
            end

            specify '#not_binominal' do
              expect(species.not_binominal?).to be_falsey
              species.taxon_name_classifications.create(type: 'TaxonNameClassification::Iczn::Unavailable::NonBinominal')
              expect(species.not_binominal?).to be_truthy
              species.save
              expect(species.cached_html).to eq('<i>Cus aus</i>')
            end

            specify '#cached_original_combination_html is not changed' do
              expect(species.cached_original_combination_html).to eq('<i>Bus aus</i>')
            end

            specify '#cached_original_combination is not changed' do
              expect(species.cached_original_combination).to eq('Bus aus')
            end
          end

          context 'changing the genus from original combination' do
            before do
              genus2.name = 'Dus'
              genus2.save
              species.reload
            end

            specify '#cached is not changed' do
              expect(species.cached).to eq('Aus aus')
            end

            specify '#cached_html is not changed' do
              expect(species.cached_html).to eq('<i>Aus aus</i>')
            end

            specify '#cached_original_combination' do
              expect(species.cached_original_combination).to eq('Dus aus')
            end

            specify '#cached_original_combination_html' do
              expect(species.cached_original_combination_html).to eq('<i>Dus aus</i>')
            end
          end

          context 'changing classified as' do
            before do
              family.update(name: 'Cicadellidae' )
              species.reload
            end

            specify '#cached_classified_as' do
              expect(species.cached_classified_as).to eq('(as Cicadellidae)')
            end

            specify '#created_at' do
              expect(species.created_at).to eq(t)
            end
          end
        end

        context 'other cached values' do
          let!(:genus3) { FactoryBot.create(:relationship_genus, name: 'Ba', parent: family) }

          context 'not binominal cached' do
            let!(:c1) { FactoryBot.create(:taxon_name_classification, taxon_name: genus1, type: 'TaxonNameClassification::Iczn::Unavailable::NonBinominal')}
            let!(:species) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus1, verbatim_author: 'Linnaeus', year_of_publication: 1758)}
            let!(:c2) { FactoryBot.create(:taxon_name_classification, taxon_name: species, type: 'TaxonNameClassification::Iczn::Unavailable::NonBinominal')}

            specify 'not binominal genus' do
              genus1.save!
              species.save!
              expect(genus1.cached).to eq('Aus')
              expect(species.cached).to eq('Aus aus')
            end
          end

          context 'combination of a synonym' do
            let!(:species) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus1)}
            let!(:species_syn) { FactoryBot.create(:relationship_species, name: 'bus', parent: genus1)}
            let!(:combination) {Combination.create(genus: genus1, species: species_syn) }
            let!( :r1) { FactoryBot.create(:taxon_name_relationship, subject_taxon_name: species_syn, object_taxon_name: species, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym' )}

            specify 'combination cached_valid_taxon_name_id' do
              combination.reload
              expect(combination.cached_valid_taxon_name_id).to eq(species.id)
              r2 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: species, object_taxon_name: species_syn, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym' )
              r1.destroy
              species.reload
              combination.reload
              expect(species.cached_valid_taxon_name_id).to eq(species_syn.id)
              expect(species.cached_is_valid).to be_falsey
              expect(combination.cached_valid_taxon_name_id).to eq(species_syn.id)
            end
          end

          context 'two synonym relationships' do
            let!(:species1) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus1)}
            let!(:species2) { FactoryBot.create(:relationship_species, name: 'bus', parent: genus1)}
            let!(:species_syn) { FactoryBot.create(:relationship_species, name: 'cus', parent: genus1)}
            let!( :r1) { FactoryBot.create(:taxon_name_relationship, subject_taxon_name: species_syn, object_taxon_name: species1, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym' )}
            let!( :r2) { FactoryBot.create(:taxon_name_relationship, subject_taxon_name: species_syn, object_taxon_name: species2, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym' )}
            let!(:source1) { FactoryBot.create(:soft_valid_bibtex_source_article, year: 1999) }
            let!(:source2) { FactoryBot.create(:soft_valid_bibtex_source_article, year: 2000) }

            specify 'valid species with one citation' do
              r1.citations.create(source: source1)
              species_syn.reload
              expect(species_syn.cached_valid_taxon_name_id).to eq(species1.id)
            end

            specify 'valid species with two citation' do
              r1.citations.create(source: source1)
              r2.citations.create(source: source2)
              species_syn.reload
              expect(species_syn.cached_valid_taxon_name_id).to eq(species2.id)
            end
          end
        end
      end
    end
  end

  context 'with the iczn hierarchy' do
    include_context 'iczn hierarchy'

    specify 'ICZN #cached_author_year' do
      expect(subspecies.reload.cached_author_year).to eq('McAtee, 1900')
    end

    specify 'ICZN #cached_html' do
      expect(subspecies.cached_html).to eq('<i>Erythroneura</i> (<i>Erythroneura</i>) <i>vitis vitata</i>')
    end

    specify 'ICZN misspelling' do
      g1 = FactoryBot.create(:relationship_genus, parent: family, name: 'Aus')
      g2 = FactoryBot.create(:relationship_genus, parent: family, name: 'Bus')
      s = FactoryBot.create(:relationship_species, parent: g1, name: 'aus', year_of_publication: 1900, verbatim_author: 'McAtee')
      s2 = FactoryBot.create(:relationship_species, parent: g1, name: 'ausus', year_of_publication: 1905, verbatim_author: 'Author')
      s.original_genus = g1
      s.original_species = s
      s2.original_genus = g2
      s2.original_species = s
      s.save!
      s.reload
      s2.save!
      s2.reload
      expect(s2.cached_author_year).to eq('(Author, 1905)')
      expect(s2.original_author_year).to eq('Author, 1905')
      TaxonNameRelationship::Iczn::Invalidating::Usage::Misspelling.create!(subject_taxon_name: s2, object_taxon_name: s)
      s2.reload
      expect(s2.cached_author_year).to eq('(McAtee, 1900)')
      expect(s2.original_author_year).to eq('(McAtee, 1900)')
    end

    specify 'family cached_author_year' do

      expect(family.cached_author_year).to eq('Say, 1800')

    end

    specify 'species cached_author_year with parentheses' do

      sp = FactoryBot.create(:relationship_species, parent: genus, year_of_publication: 2000, verbatim_author: '(Dmitriev)')
      expect(sp.cached_author_year).to eq('(Dmitriev, 2000)')

    end

    specify 'species original combination with verbatim_name' do

      sp = FactoryBot.create(:relationship_species, name: 'albonigra', verbatim_name: 'albo-nigra', parent: genus)
      sp.update(original_genus: genus)
      expect(sp.cached_html).to eq('<i>Erythroneura albonigra</i>')

    end

    specify 'nil author and year - cached value should be empty' do
      t = subspecies.ancestor_at_rank('kingdom')
      expect(t.cached_author_year).to eq(nil)
    end

    specify 'author without parentheses' do
      c = FactoryBot.build(:relationship_species, parent: nil, verbatim_author: 'Dmitriev', year_of_publication: 2000)
      expect(c.get_author_and_year).to eq('Dmitriev, 2000')
    end

    context 'no OriginalCombination relationships' do
      let(:ssp) { Protonym.create(rank_class: Ranks.lookup(:iczn, :subspecies), name: 'vitata', parent: species) }

      specify '#get_genus_species (original) is nil' do
        expect(ssp.get_genus_species(:original, :self).nil?).to be_truthy
        expect(ssp.get_genus_species(:original, :alternative).nil?).to be_truthy
      end

      specify 'original combination and primary homonyms are not cached' do
        ssp.save
        expect(ssp.cached_original_combination.nil?).to be_truthy
        expect(ssp.cached_primary_homonym.nil?).to be_truthy
        expect(ssp.cached_primary_homonym_alternative_spelling.nil?).to be_truthy
      end

      specify 'secondary homonyms are cached' do
        ssp.save
        expect(ssp.cached_secondary_homonym).to eq('Erythroneura vitata')
        expect(ssp.cached_secondary_homonym_alternative_spelling).to eq('Erythroneura uitata')
      end
    end

    context 'cached homonyms' do
      # Values here depend on names only, not the original Sources
      let(:iczn_hierarchy_sources) { false }

      let!(:g1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: tribe, year_of_publication: 1999) }
      let!(:g2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: tribe, year_of_publication: 2000) }
      let!(:s1) { FactoryBot.create(:relationship_species, name: 'vitatus', parent: g1, year_of_publication: 1999) }
      let!(:s2) { FactoryBot.create(:relationship_species, name: 'vitatta', parent: g2, year_of_publication: 2000) }

      specify 'family-group names are valid' do
        expect(family.valid?).to be_truthy
        expect(tribe.valid?).to be_truthy
      end

      specify 'genera are valid' do
        expect(g1.valid?).to be_truthy
        expect(g2.valid?).to be_truthy
      end

      specify 'species are valid' do
        expect(s1.valid?).to be_truthy
        expect(s2.valid?).to be_truthy
      end

      specify 'family-group primary homonyms' do
        expect(family.cached_primary_homonym).to eq('Cicadellidae')
        expect(tribe.cached_primary_homonym).to eq('Erythroneurini')
        expect(tribe.cached_primary_homonym_alternative_spelling).to eq('Erythroneuridae')
      end

      specify 'genus primary homonyms' do
        expect(g1.cached_primary_homonym).to eq('Aus')
        expect(g2.cached_primary_homonym).to eq('Bus')
      end

      specify 'species without an original genus have no primary homonym' do
        expect(s1.cached_primary_homonym.blank?).to be_truthy
        expect(s2.cached_primary_homonym.blank?).to be_truthy
      end

      specify 'names above species have no secondary homonym' do
        expect(family.cached_secondary_homonym.blank?).to be_truthy
        expect(g1.cached_secondary_homonym.blank?).to be_truthy
        expect(g2.cached_secondary_homonym.blank?).to be_truthy
      end

      specify 'species secondary homonyms' do
        expect(s1.save).to be_truthy
        expect(s1.cached_secondary_homonym).to eq('Aus vitatus')
        expect(s2.save).to be_truthy
      end

      specify 'species secondary homonym, second genus' do
        s2.save
        expect(s2.cached_secondary_homonym).to eq('Bus vitatta')
      end

      context 'with original genus' do
        before do
          s1.original_genus = g1
          s2.original_genus = g1
          s1.save!
          s2.save!
          s1.reload
          s2.reload
        end

        specify 'primary homonyms use the original genus' do
          expect(s1.cached_primary_homonym).to eq('Aus vitatus')
          expect(s2.cached_primary_homonym).to eq('Aus vitatta')
        end

        specify 'secondary homonyms use the current genus' do
          s1.save
          s2.save
          expect(s1.cached_secondary_homonym).to eq('Aus vitatus')
          expect(s2.cached_secondary_homonym).to eq('Bus vitatta')
        end

        specify 'primary homonym alternative spellings' do
          s1.save
          s2.save
          expect(s1.cached_primary_homonym_alternative_spelling).to eq('Aus uitata')
          expect(s2.cached_primary_homonym_alternative_spelling).to eq('Aus uitata')
        end

        specify 'secondary homonym alternative spellings' do
          s1.save
          s2.save
          expect(s1.cached_secondary_homonym_alternative_spelling).to eq('Aus uitata')
          expect(s2.cached_secondary_homonym_alternative_spelling).to eq('Bus uitata')
        end
      end
    end

    context 'mismatching cached values' do
      # Values here depend on names only, not the original Sources
      let(:iczn_hierarchy_sources) { false }

      let(:g) { FactoryBot.create(:relationship_genus, name: 'Cus', parent: family) }
      let(:s) { FactoryBot.build(:relationship_species, name: 'dus', parent: g) }

      specify 'missing cached values' do
        s.save
        s.update_column(:cached_original_combination, 'aaa')
        s.soft_validate(only_sets: :cached_names)
        expect(s.soft_validations.messages_on(:base).count).to eq(1)
        s.fix_soft_validations
        s.soft_validate(only_sets: :cached_names)
        expect(s.soft_validations.messages_on(:base).empty?).to be_truthy
      end
    end

  end

  context 'ICN' do
    include_context 'icn hierarchy'

    specify 'variety cached_html' do
      expect(icn_variety.cached_html).to eq('<i>Aus</i> (<i>Aus</i>) <i>aaa</i> subsp. <i>bbb</i> var. <i>ccc</i>')
    end
  end
end
