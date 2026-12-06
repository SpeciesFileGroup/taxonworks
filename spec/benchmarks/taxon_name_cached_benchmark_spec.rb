require 'rails_helper'

# Reports query counts and timing for TaxonName cached-value cascades (#5213).
#
#   TAXONWORKS_TEST_BENCHMARK=true BENCHMARK_LABEL=baseline \
#     bundle exec rspec spec/benchmarks/taxon_name_cached_benchmark_spec.rb
#
# Each scenario also writes a snapshot of every TaxonName cached_* value
# (ids replaced by creation order) so runs can be diffed for exactness.
#
# Output: claude/log/5213/bench/<label>/
#
describe 'TaxonName cached cascade benchmarks', type: :model, benchmark: true, group: [:nomenclature] do

  def cached_columns
    @cached_columns ||= TaxonName.column_names.select { |c| c.start_with?('cached') }
  end

  let(:label) { ENV['BENCHMARK_LABEL'] || 'unlabeled' }
  let(:output_dir) { Rails.root.join('claude', 'log', '5213', 'bench', label) }

  let(:root) { FactoryBot.create(:root_taxon_name) }
  let(:family) { Protonym.create!(name: 'Aidae', rank_class: Ranks.lookup(:iczn, :family), parent: root) }

  let(:source) do
    Source::Bibtex.create!(
      bibtex_type: 'article', title: 'Benchmark title', author: 'Smith, J. and Jones, K.', year: 1900
    )
  end

  let(:person) { Person::Vetted.create!(last_name: 'Fitch', first_name: 'Asa') }

  # Digits are not permitted in names
  def latin(prefix, i)
    prefix + i.to_s.tr('0-9', 'abcdefghij') + 'us'
  end

  def genus!(name, parent: family)
    Protonym.create!(name:, rank_class: Ranks.lookup(:iczn, :genus), parent:, verbatim_author: 'Say', year_of_publication: 1850)
  end

  def species!(name, genus, original_genus: genus, author: 'Say', year: 1860)
    s = Protonym.create!(name:, rank_class: Ranks.lookup(:iczn, :species), parent: genus, verbatim_author: author, year_of_publication: year)
    TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: original_genus, object_taxon_name: s)
    TaxonNameRelationship::OriginalCombination::OriginalSpecies.create!(subject_taxon_name: s, object_taxon_name: s)
    s
  end

  def combination!(genus, species)
    Combination.create!(genus:, species:)
  end

  def snapshot
    rows = TaxonName.order(:id).pluck(:id, :type, :name, *cached_columns)
    positions = rows.each_with_index.to_h { |r, i| [r[0], i] }
    valid_index = cached_columns.index('cached_valid_taxon_name_id')

    rows.collect do |r|
      v = r[3..]
      v[valid_index] = positions[v[valid_index]] if valid_index
      [r[1], r[2]] + v.collect { |x| x.respond_to?(:iso8601) ? x.iso8601 : x }
    end
  end

  def record(scenario, &block)
    statements = []
    result = SqlQueryCounter.count(statements:, &block)
    snap = snapshot

    FileUtils.mkdir_p(output_dir)
    File.write(output_dir.join("#{scenario}.json"), JSON.pretty_generate(snap))
    File.write(output_dir.join("#{scenario}.sql"), statements.join(";\n") + "\n")
    File.open(output_dir.join('summary.tsv'), 'a') do |f|
      f.puts [scenario, result[:total], result[:select], result[:update], result[:insert], result[:delete], result[:seconds], Digest::MD5.hexdigest(snap.to_json)].join("\t")
    end

    puts "\n#{label}\t#{scenario}\t#{result.inspect}"
    result
  end

  before(:all) do
    dir = Rails.root.join('claude', 'log', '5213', 'bench', ENV['BENCHMARK_LABEL'] || 'unlabeled')
    FileUtils.mkdir_p(dir)
    File.write(dir.join('summary.tsv'), %w{scenario total select update insert delete seconds snapshot_md5}.join("\t") + "\n")
  end

  specify '01 create genus' do
    family
    record('01_create_genus') { genus!('Aus') }
  end

  specify '02 create species with original combination' do
    g = genus!('Aus')
    record('02_create_species_with_oc') { species!('bus', g) }
  end

  specify '03 rename genus with 20 species, each with a combination' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    species = (1..20).collect { |i| species!(latin("sp", i), g) }
    species.each { |s| combination!(g2, s) }

    record('03_rename_genus_20_species') { g.update!(name: 'Xus') }
  end

  specify '04 synonymize species with 10 existing synonyms' do
    g = genus!('Aus')
    valid = species!('valid', g, year: 1800)
    (1..10).each do |i|
      s = species!(latin("syn", i), g, year: 1900 + i)
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: s, object_taxon_name: valid)
    end
    junior = species!('junior', g, year: 1950)

    record('04_synonymize_with_10_synonyms') do
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: junior, object_taxon_name: valid)
    end
  end

  specify '05 add fossil classification to species with combinations' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    s = species!('bus', g)
    combination!(g2, s)

    record('05_fossil_classification') do
      TaxonNameClassification::Iczn::Fossil.create!(taxon_name: s)
    end
  end

  specify '06 change source year cited as original by 10 names' do
    g = genus!('Aus')
    names = (1..10).collect { |i| species!(latin("sp", i), g, author: nil, year: nil) }
    names.each { |n| Citation.create!(citation_object: n, source:, is_original: true) }

    record('06_change_source_year_10_names') { source.update!(year: 1901) }
  end

  specify '07 change person last name, author of 10 names' do
    g = genus!('Aus')
    names = (1..10).collect { |i| species!(latin("sp", i), g, author: nil) }
    names.each { |n| n.taxon_name_authors << person }

    record('07_change_person_10_names') { person.update!(last_name: 'Fitchii') }
  end

  specify '08 create combination' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    s = species!('bus', g)

    record('08_create_combination') { combination!(g2, s) }
  end

  specify '09 original citation added to synonymy relationship' do
    g = genus!('Aus')
    valid = species!('valid', g, year: 1800)
    syn = species!('syn', g, year: 1900)
    r = TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: syn, object_taxon_name: valid)

    record('09_citation_on_synonym_relationship') { Citation.create!(citation_object: r, source:, is_original: true) }
  end

  # A load: 20 species, each with original combination, citation, and a combination
  def load_names!
    g = genus!('Aus')
    g2 = genus!('Cus')
    (1..20).each do |i|
      s = species!(latin('sp', i), g, author: nil, year: nil)
      Citation.create!(citation_object: s, source:, is_original: true)
      combination!(g2, s)
    end
  end

  specify '11 load 20 species, incremental' do
    family
    record('11_load_incremental') { load_names! }
  end

  specify '12 load 20 species, batch' do
    family
    record('12_load_batch') { Shared::Taxonomy::Batch.run { load_names! } }
  end

  specify '13 rename genus used in 20 combinations' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    species = (1..20).collect { |i| species!(latin('sp', i), g) }
    species.each { |s| combination!(g2, s) }

    record('13_rename_genus_in_20_combinations') { g2.update!(name: 'Xus') }
  end

  specify '14 synonymize species with 10 synonyms, each with a combination' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    valid = species!('valid', g, year: 1800)
    combination!(g2, valid)
    (1..10).each do |i|
      s = species!(latin('syn', i), g, year: 1900 + i)
      combination!(g2, s)
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: s, object_taxon_name: valid)
    end
    junior = species!('junior', g, year: 1950)
    combination!(g2, junior)

    record('14_synonymize_with_combinations') do
      TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: junior, object_taxon_name: valid)
    end
  end

  specify '15 destroy synonym relationship among 10 synonyms' do
    g = genus!('Aus')
    valid = species!('valid', g, year: 1800)
    r = nil
    (1..10).each do |i|
      s = species!(latin('syn', i), g, year: 1900 + i)
      r = TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: s, object_taxon_name: valid)
    end

    record('15_destroy_synonym_relationship') { r.destroy! }
  end

  specify '16 toggle original citation on a name' do
    g = genus!('Aus')
    s = species!('bus', g, author: nil, year: nil)
    c = Citation.create!(citation_object: s, source:, is_original: false)

    record('16_toggle_original_citation') { c.update!(is_original: true) }
  end

  specify '17 toggle original citation on a synonym relationship' do
    g = genus!('Aus')
    valid = species!('valid', g, year: 1800)
    syn = species!('syn', g, year: 1900)
    r = TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: syn, object_taxon_name: valid)
    c = Citation.create!(citation_object: r, source:, is_original: false)

    record('17_toggle_original_citation_on_relationship') { c.update!(is_original: true) }
  end

  specify '18 valid classification on a synonym with combinations' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    valid = species!('valid', g, year: 1800)
    syn = species!('syn', g, year: 1900)
    combination!(g2, syn)
    TaxonNameRelationship::Iczn::Invalidating::Synonym::Subjective.create!(subject_taxon_name: syn, object_taxon_name: valid)

    record('18_valid_classification_on_synonym') do
      TaxonNameClassification::Iczn::Available::Valid.create!(taxon_name: syn)
    end
  end

  specify '10 move species to new genus' do
    g = genus!('Aus')
    g2 = genus!('Cus')
    s = species!('bus', g)
    combination!(g2, s)

    record('10_move_species') { s.update!(parent: g2) }
  end
end
