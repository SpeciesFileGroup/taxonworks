require 'rails_helper'

describe Shared::Taxonomy::Rebuild, type: :model, group: [:nomenclature] do

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:genus) { Protonym.create!(name: 'Aus', rank_class: Ranks.lookup(:iczn, :genus), parent: root) }
  let!(:species) { Protonym.create!(name: 'bus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }
  let!(:species2) { Protonym.create!(name: 'cus', rank_class: Ranks.lookup(:iczn, :species), parent: genus) }

  let(:ids) { [root.id, genus.id, species.id, species2.id] }

  def updates
    s = []
    SqlQueryCounter.count(statements: s) { yield }
    s.grep(/\A\s*UPDATE/i)
  end

  specify 'current values are not rewritten' do
    expect(updates { Shared::Taxonomy::Rebuild.new(ids).run }).to be_empty
  end

  specify 'only changed names are written' do
    species.update_columns(cached: 'stale', cached_author_year: 'stale')
    u = updates { Shared::Taxonomy::Rebuild.new(ids).run }
    expect(u.size).to eq(1)
    expect(species.reload.cached).to eq('Aus bus')
    expect(species.cached_author_year).to be_nil
  end

  specify 'only changed columns are written' do
    species.update_columns(cached: 'stale')
    u = updates { Shared::Taxonomy::Rebuild.new(ids).run }
    expect(u.first).to match(/SET "cached" = /)
    expect(u.first).not_to match(/cached_html/)
  end

  specify 'gender is restored' do
    TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus)
    genus.update_columns(cached_gender: nil)
    Shared::Taxonomy::Rebuild.new(ids).run
    expect(genus.reload.cached_gender).to eq('masculine')
  end

  specify 'gender is loaded once per slice' do
    TaxonNameClassification::Latinized::Gender::Masculine.create!(taxon_name: genus)
    s = []
    SqlQueryCounter.count(statements: s) { Shared::Taxonomy::Rebuild.new(ids).run }
    expect(s.grep(/Latinized::Gender/).size + s.grep(/taxon_name_classifications.*LIKE/).size).to be <= 1
  end
end
