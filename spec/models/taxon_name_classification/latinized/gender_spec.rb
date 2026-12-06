require 'rails_helper'

describe TaxonNameClassification::Latinized::Gender, type: :model, group: [:nomenclature] do

  specify 'sets cached_genus' do
    g = Protonym.create(name: 'Llmala', rank_class: Ranks.lookup(:iczn, :genus), parent: FactoryBot.create(:root_taxon_name))
    TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: g)
    expect(g.cached_gender).to eq('feminine')
  end

  specify 'clears cached_gender on the taxon name when destroyed' do
    g = Protonym.create!(name: 'Llmala', rank_class: Ranks.lookup(:iczn, :genus), parent: FactoryBot.create(:root_taxon_name))
    c = TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: g)
    expect(g.reload.cached_gender).to eq('feminine')
    c.destroy
    expect(g.reload.cached_gender).to be_nil
  end

  specify 'updates cached name of descendant species when gender is set and removed' do
    genus = FactoryBot.create(:iczn_genus, parent: FactoryBot.create(:root_taxon_name))
    species = Protonym.create!(
      name: 'alta',
      masculine_name: 'altus',
      parent: genus,
      rank_class: Ranks.lookup(:iczn, :species)
    )

    c = TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus)
    expect(species.reload.cached).to include('altus')

    c.destroy
    expect(species.reload.cached).to include('alta')
    expect(species.reload.cached).not_to include('altus')
  end

  specify 'is not valid for non-genus ranks' do
    root = FactoryBot.create(:root_taxon_name)
    family = Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root)
    classification = TaxonNameClassification::Latinized::Gender::Masculine.new(taxon_name: family)
    expect(classification.valid?).to be false
    expect(classification.errors[:taxon_name]).to include('Gender is only applicable to genus names')
  end

  context 'subsequent combinations' do
    let(:genus) { FactoryBot.create(:iczn_genus, parent: FactoryBot.create(:root_taxon_name)) }

    let(:species) {
      Protonym.create!(
        name: 'alta',
        masculine_name: 'altus',
        feminine_name: 'alta',
        parent: genus,
        rank_class: Ranks.lookup(:iczn, :species)
      )
    }

    let(:combination) { Combination.create!(genus: genus, species: species) }

    specify 'freezes verbatim_name to the pre-change spelling when the gender change alters the ending' do
      masculine = TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus)
      expect(combination.reload.cached).to include('altus')

      masculine.destroy
      TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: genus)
      combination.reload

      expect(combination.verbatim_name).to include('altus')
      expect(combination.cached).to include('altus') # left as the pre-change (now pinned) spelling
    end

    specify 'does not set verbatim_name when the gender change does not alter the ending' do
      invariant_species = Protonym.create!(
        name: 'nigra',
        masculine_name: 'nigra',
        feminine_name: 'nigra',
        parent: genus,
        rank_class: Ranks.lookup(:iczn, :species)
      )
      invariant_combination = Combination.create!(genus: genus, species: invariant_species)

      masculine = TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus)
      expect(invariant_combination.reload.verbatim_name).to be_nil

      masculine.destroy
      TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: genus)
      invariant_combination.reload

      expect(invariant_combination.verbatim_name).to be_nil
      expect(invariant_combination.cached).to include('nigra')
    end

    specify 'leaves an already-explicit verbatim_name untouched' do
      explicit_combination = Combination.create!(genus: genus, species: species, verbatim_name: 'Verbatimus explicitus')

      TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus)
      explicit_combination.reload

      expect(explicit_combination.verbatim_name).to eq('Verbatimus explicitus')
      expect(explicit_combination.cached).to eq('Verbatimus explicitus')
    end
  end

  context 'TaxonName gender methods' do

    let!(:root) { FactoryBot.create(:root_taxon_name) }
    let!(:genus) { Protonym.create!(name: 'Erythroneura', parent: root, rank_class: Ranks.lookup(:iczn, :genus)) }
    let!(:subspecies) { Protonym.create!(name: 'vitata', parent: genus, rank_class: Ranks.lookup(:iczn, :subspecies)) }
    let(:species) { Protonym.create!(name: 'vitis', parent: genus, rank_class: Ranks.lookup(:iczn, :species) ) }

    context 'asserting gender with a TaxonNameClassification' do
      before {
        genus.update(taxon_name_classifications_attributes: [{type: 'TaxonNameClassification::Latinized::Gender::Masculine' }])
      }

      specify '#gender_instance' do
        expect(genus.gender_instance).to eq(genus.taxon_name_classifications.first)
      end

      specify '#gender_class' do
        expect(genus.gender_class).to eq(TaxonNameClassification::Latinized::Gender::Masculine)
      end
    end

    context 'modifying gender' do
      let!(:gender) { TaxonNameClassification::Latinized::Gender::Masculine.create!(
        taxon_name: genus)}

      specify 'with no attributes' do
        expect(species.get_full_name_html(species.get_full_name)).to eq('<i>Erythroneura vitis</i>')
      end

      context 'with gender attributes set' do
        before do
          species.update!(
            masculine_name: 'vitus',
            feminine_name: 'vita',
            neuter_name: 'vitum'
          )
        end

        specify 'name is valid' do
          expect(species.valid?).to be_truthy
        end

        context 'ending changes with TaxonNameClassification' do
          specify 'when classified as masculine' do
            gender.update_attribute(:type, 'TaxonNameClassification::Latinized::Gender::Masculine')
            expect(species.get_full_name_html(species.get_full_name)).to eq('<i>Erythroneura vitus</i>')
          end

          specify 'when classified as feminine' do
            gender.update_attribute(:type, 'TaxonNameClassification::Latinized::Gender::Feminine')
            expect(species.get_full_name_html(species.get_full_name)).to eq('<i>Erythroneura vita</i>')
          end

          specify 'when classified as neuter' do
            gender.update_attribute(:type, 'TaxonNameClassification::Latinized::Gender::Neuter')
            expect(species.get_full_name_html(species.get_full_name)).to eq('<i>Erythroneura vitum</i>')
          end
        end
      end
    end
  end

  context 'cached names of species' do

    # !! These must be created to cascade descendant cached values in before
    let!(:family) { FactoryBot.create(:relationship_family, name: 'Cicadidae', verbatim_name: 'Cicadaria') }
    let!(:genus1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
    let!(:genus2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
    let!(:species) { FactoryBot.create(:relationship_species, name: 'aus', parent: genus1, verbatim_author: 'Linnaeus', year_of_publication: 1758) }
    let!(:subspecies) { Protonym.create(name: 'aus', rank_class: Ranks.lookup(:iczn, :subspecies), parent: species) }
    let(:t) {species.created_at}

    let!(:genus3) { FactoryBot.create(:relationship_genus, name: 'Ba', parent: family) }

    context 'species names, genus with gender change' do
      let(:species) {
        FactoryBot.create(
          :relationship_species,
          name: 'aus',
          parent: genus1,
          verbatim_author: 'Linnaeus',
          year_of_publication: 1758,
          masculine_name: 'aus',
          feminine_name: 'aa',
          neuter_name: 'aum')
      }

      let!(:c1) { TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus1) }
      let!(:c2) { TaxonNameClassification::Latinized::Gender::Feminine.create!(taxon_name: genus3) }

      specify 'case1 #cached_html' do
        expect(species.cached_html).to eq('<i>Aus aus</i>')
      end

      specify 'case1 #cached' do
        expect(species.cached).to eq('Aus aus')
      end

      context 'changing parent' do
        before do
          species.update!(parent: genus3)
          species.reload
        end

        specify 'case2 #cached_html' do
          expect(species.cached_html).to eq('<i>Ba aa</i>')
        end

        specify 'case2 #cached' do
          expect(species.cached).to eq('Ba aa')
        end
      end
    end

    context 'species names vs. gender of genus change' do

      let!(:species) { Protonym.create(name: 'aus', rank_class: Ranks.lookup(:iczn, :species),
        parent: genus1,
      # verbatim_author: 'Linnaeus',
      # year_of_publication: 1758,
        masculine_name: 'aus',
        feminine_name: 'aa',
        neuter_name: 'aum')}

      context 'masculine' do
        let!(:c1) { TaxonNameClassification::Latinized::Gender::Masculine.create!( taxon_name: genus1) }

        specify '#cached_html' do
          expect(species.cached_html).to eq('<i>Aus aus</i>')
        end

        specify '#cached' do
          expect(species.cached).to eq('Aus aus')
        end
      end

      context 'feminine' do
        let!(:c1) { TaxonNameClassification::Latinized::Gender::Feminine.create!( taxon_name: genus1) }

        specify '#cached_html' do
          expect(species.reload.cached_html).to eq('<i>Aus aa</i>')
        end

        specify '#cached' do
          expect(species.reload.cached).to eq('Aus aa')
        end
      end

    end

  end
end
