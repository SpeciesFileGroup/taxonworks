require 'rails_helper'

describe BatchLoad::Import::AssertedDistributions, type: :model do
  let(:user) { User.find(1) }
  let(:project) { Project.find(1) }

  context 'Otu id, Geographic Area id, Source id' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/otuid_gaid_sourceid.csv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:ga) { FactoryBot.create(:valid_geographic_area, id: 110) }
    let!(:source) { FactoryBot.create(:valid_source, id: 120) }

    before { import.create }

    specify '#create_attempted' do
      expect(import.create_attempted).to eq(true)
    end

    specify '#valid_objects' do
      expect(import.valid_objects.count).to eq(1)
    end

    specify '#successful_rows' do
      expect(import.successful_rows).to be_truthy
    end

    specify '#total_records_created' do
      expect(import.total_records_created).to eq(1)
    end

    specify 'created asserted distribution' do
      expect(AssertedDistribution.count).to eq(1)
    end
  end

  context 'All text fields, no ids' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/all_text.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu1) { FactoryBot.create(:valid_otu, name: 'Triumph') }
    let!(:otu2) { FactoryBot.create(:valid_otu, name: 'Dust') }

    let!(:ga) { FactoryBot.create(:valid_geographic_area, name: 'Mallow') }
    let!(:state) { FactoryBot.create(:level1_geographic_area, name: 'Tumbler') }
    let!(:country) {
      c = state.parent
      c.update!(name: 'Piggy')
      c
    }

    let!(:source1) { FactoryBot.create(:valid_source, doi: '10.11646/zootaxa.5174.4.4') }
    # cached == verbatim
    let!(:source2) { Source::Verbatim.create!(verbatim: 'Butters') }

    before { import.create }

    specify '#create_attempted' do
      expect(import.create_attempted).to eq(true)
    end

    specify '#valid_objects' do
      expect(import.valid_objects.count).to eq(2)
    end

    specify '#successful_rows' do
      expect(import.successful_rows).to be_truthy
    end

    specify '#total_records_created' do
      expect(import.total_records_created).to eq(2)
    end

    specify 'created asserted distributions' do
      expect(AssertedDistribution.count).to eq(2)
    end

    specify 'expected asserted distribution data' do
      expect(AssertedDistribution.all.map{|ad| ad.asserted_distribution_object.name}).to eq(['Triumph', 'Dust'])
      expect(AssertedDistribution.all.map{|ad| ad.asserted_distribution_shape.name}).to eq(['Mallow', 'Tumbler'])
      expect(AssertedDistribution.all.map{|ad| ad.sources.map(&:type)}).to eq([['Source::Bibtex'], ['Source::Verbatim']])
    end
  end

  context 'Citation matches after stripping italics tags' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/citation_strip_html.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu) { FactoryBot.create(:valid_otu, name: 'Alpha') }
    let!(:ga) { FactoryBot.create(:valid_geographic_area, name: 'Mallow') }
    let!(:source) {
      Source::Verbatim.create!(
        verbatim: 'Miyamoto, S. (1956) Anatomy of bug. <i>Shin. Konchu</i>, 9(4), 18-23.'
      )
    }

    before { import.create }

    specify 'created asserted distribution with citation' do
      expect(import.total_records_created).to eq(1)
      expect(AssertedDistribution.count).to eq(1)
      expect(AssertedDistribution.first.sources).to contain_exactly(source)
    end
  end

  context 'Name and taxon_name columns resolve OTU' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/taxon_name.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:taxon_name_one) { FactoryBot.create(:valid_taxon_name, name: 'Adidae') }
    let!(:taxon_name_two) { FactoryBot.create(:valid_taxon_name, name: 'Bididae') }
    let!(:otu_one) { FactoryBot.create(:valid_otu, name: 'Alpha', taxon_name: taxon_name_one) }
    let!(:otu_two) { FactoryBot.create(:valid_otu, name: 'Beta', taxon_name: taxon_name_two) }
    let!(:ga) { FactoryBot.create(:valid_geographic_area, name: 'Fallow') }
    let!(:source) { FactoryBot.create(:valid_source, id: 121) }

    before { import.create }

    specify 'created asserted distributions via name and taxon_name' do
      expect(import.total_records_created).to eq(2)
      expect(AssertedDistribution.count).to eq(2)
      expect(AssertedDistribution.all.map(&:asserted_distribution_object)).to match_array([otu_one, otu_two])
    end

    specify 'uses taxon_name column when provided' do
      taxon_name_distribution = AssertedDistribution.find_by(
        asserted_distribution_object_id: otu_two.id,
        asserted_distribution_object_type: 'Otu'
      )

      expect(taxon_name_distribution).to be_present
    end
  end

  context 'Name column prefers OTU name over taxon_name' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/name_precedence.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu_name_match) { FactoryBot.create(:valid_otu, name: 'Alpha', taxon_name: FactoryBot.create(:valid_taxon_name, name: 'Gammaidae')) }
    let!(:otu_taxon_name_match) { FactoryBot.create(:valid_otu, name: 'Different', taxon_name: FactoryBot.create(:valid_taxon_name, name: 'Alphaidae')) }
    let!(:ga) { FactoryBot.create(:valid_geographic_area, name: 'Fallow') }
    let!(:source) { FactoryBot.create(:valid_source, id: 121) }

    before { import.create }

    specify 'resolves to OTU name match' do
      expect(import.total_records_created).to eq(1)
      expect(AssertedDistribution.count).to eq(1)
      expect(AssertedDistribution.first.asserted_distribution_object).to eq(otu_name_match)
    end
  end

  context 'Gazetteer id' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/gazetteer_id.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:gazetteer) { FactoryBot.create(:valid_gazetteer, id: 110) }
    let!(:source) { FactoryBot.create(:valid_source, id: 120) }

    before { import.create }

    specify '#create_attempted' do
      expect(import.create_attempted).to eq(true)
    end

    specify '#valid_objects' do
      expect(import.valid_objects.count).to eq(1)
    end

    specify '#total_records_created' do
      expect(import.total_records_created).to eq(1)
    end

    specify 'created asserted distribution with gazetteer shape' do
      expect(AssertedDistribution.count).to eq(1)
      ad = AssertedDistribution.first
      expect(ad.asserted_distribution_shape).to eq(gazetteer)
      expect(ad.asserted_distribution_shape_type).to eq('Gazetteer')
    end
  end

  context 'Gazetteer id is ignored when geographic_area_id is present' do
    let(:file_name) { 'spec/files/batch/asserted_distribution/gazetteer_id_ignored.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:ga) { FactoryBot.create(:valid_geographic_area, id: 110) }
    let!(:gazetteer) { FactoryBot.create(:valid_gazetteer, id: 999) }
    let!(:source) { FactoryBot.create(:valid_source, id: 120) }

    before { import.create }

    specify '#total_records_created' do
      expect(import.total_records_created).to eq(1)
    end

    specify 'uses geographic_area, not gazetteer' do
      expect(AssertedDistribution.count).to eq(1)
      ad = AssertedDistribution.first
      expect(ad.asserted_distribution_shape).to eq(ga)
      expect(ad.asserted_distribution_shape_type).to eq('GeographicArea')
    end
  end

  context 'More than one citation for the same OTU and area' do
    # line 1: new AD (otu 100, ga 110, source 120)
    # line 2: same pair as line 1, new source -> citation on line 1's AD
    # line 3: pair of an existing AD, new source -> citation on existing AD
    # line 4: pair and source of an existing AD -> parse error
    # line 5: repeats line 2 -> parse error
    let(:file_name) { 'spec/files/batch/asserted_distribution/multiple_citations.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file)
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:ga1) { FactoryBot.create(:valid_geographic_area, id: 110) }
    let!(:ga2) { FactoryBot.create(:valid_geographic_area, id: 111) }
    let!(:source1) { FactoryBot.create(:valid_source, id: 120) }
    let!(:source2) { FactoryBot.create(:valid_source, id: 121) }

    let!(:existing_ad) {
      AssertedDistribution.create!(
        asserted_distribution_object: otu,
        asserted_distribution_shape: ga2,
        source: source2
      )
    }

    let(:new_ad) {
      AssertedDistribution.find_by(
        asserted_distribution_object: otu, asserted_distribution_shape: ga1
      )
    }

    context 'preview' do
      before { import }

      specify 'rows for an already seen pair are valid citations' do
        expect(import.processed_rows[2].objects[:citations].first).to be_valid
        expect(import.processed_rows[3].objects[:citations].first).to be_valid
      end

      specify 'existing citation is a parse error' do
        expect(import.processed_rows[4].parse_errors).to contain_exactly(
          'Source is already cited on the existing ' \
            'asserted distribution for this OTU and area.'
        )
        expect(import.processed_rows[4].all_objects).to be_empty
      end

      specify 'repeated line is a parse error' do
        expect(import.processed_rows[5].parse_errors).to contain_exactly(
          'Duplicates the OTU, area and source of line 2.'
        )
        expect(import.processed_rows[5].all_objects).to be_empty
      end

      specify 'invalid citation does not invalidate the earlier line' do
        import.processed_rows[2].objects[:citations].first.source = nil
        expect(
          import.processed_rows[1].objects[:asserted_distributions].first
        ).to be_valid
      end
    end

    context 'existing citation has pages' do
      before do
        existing_ad.citations.first.update!(pages: '12')
        import
      end

      specify 'existing citation is still a parse error' do
        expect(import.processed_rows[4].parse_errors).to contain_exactly(
          'Source is already cited on the existing ' \
            'asserted distribution for this OTU and area.'
        )
        expect(import.processed_rows[4].all_objects).to be_empty
      end
    end

    context 'create' do
      before { import.create }

      specify '#total_records_created' do
        expect(import.total_records_created).to eq(3)
      end

      specify '#asserted_distributions_created' do
        expect(import.asserted_distributions_created).to eq(1)
      end

      specify '#citations_created' do
        expect(import.citations_created).to eq(3)
      end

      specify 'does not duplicate asserted distributions' do
        expect(AssertedDistribution.count).to eq(2)
      end

      specify 'adds citations to asserted distribution created from the file' do
        expect(new_ad.sources).to contain_exactly(source1, source2)
      end

      specify 'adds citation to existing asserted distribution' do
        expect(existing_ad.reload.sources).to contain_exactly(source1, source2)
      end
    end
  end

  context 'is_original and pages columns' do
    # line 1: new AD (ga 110), pages 12, blank is_original -> checkbox value
    # line 2: line 1's AD, pages 13-14, is_original T
    # line 3: new AD (ga 111), is_original false
    # line 4: new AD (ga 112), unrecognized is_original -> parse error
    # line 5: existing AD (ga 113, has an original citation), new source,
    #   TRUE -> parse error
    # line 6: as line 5 (not a duplicate, line 5 failed), pages 5, blank
    #   is_original -> not original
    let(:file_name) { 'spec/files/batch/asserted_distribution/is_original_and_pages.tsv' }
    let(:upload_file) { Rack::Test::UploadedFile.new(file_name) }
    let(:is_original_default) { nil }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: upload_file,
      is_original_default:)
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:ga1) { FactoryBot.create(:valid_geographic_area, id: 110) }
    let!(:ga2) { FactoryBot.create(:valid_geographic_area, id: 111) }
    let!(:ga3) { FactoryBot.create(:valid_geographic_area, id: 112) }
    let!(:ga4) { FactoryBot.create(:valid_geographic_area, id: 113) }
    let!(:source1) { FactoryBot.create(:valid_source, id: 120) }
    let!(:source2) { FactoryBot.create(:valid_source, id: 121) }

    let!(:existing_ad) {
      AssertedDistribution.create!(
        asserted_distribution_object: otu,
        asserted_distribution_shape: ga4,
        source: source2 # original
      )
    }

    let(:existing_original_error) {
      'The existing asserted distribution for this OTU and area ' \
        'already has an original citation.'
    }

    def new_ad_citation(line)
      import.processed_rows[line].objects[:asserted_distributions]
        .first.citations.first
    end

    def citation(line)
      import.processed_rows[line].objects[:citations].first
    end

    context 'checkbox unchecked' do
      before { import }

      specify 'blank is_original on a new asserted distribution is not original' do
        expect(new_ad_citation(1).is_original).to be_nil
      end

      specify 'pages on a new asserted distribution' do
        expect(new_ad_citation(1).pages).to eq('12')
      end

      specify 'T makes a later citation original' do
        expect(citation(2).is_original).to eq(true)
        expect(citation(2).pages).to eq('13-14')
      end

      specify 'false is not original' do
        expect(new_ad_citation(3).is_original).to be_nil
      end

      specify 'unrecognized is_original is a parse error' do
        expect(import.processed_rows[4].parse_errors).to contain_exactly(
          "Unrecognized is_original value 'yes'."
        )
        expect(import.processed_rows[4].all_objects).to be_empty
      end

      specify 'second original citation on an existing asserted distribution is a parse error' do
        expect(import.processed_rows[5].parse_errors).to contain_exactly(
          existing_original_error
        )
        expect(import.processed_rows[5].all_objects).to be_empty
      end

      specify 'pages and no is_original on an existing asserted distribution' do
        expect(citation(6).is_original).to be_nil
        expect(citation(6).pages).to eq('5')
      end
    end

    context 'checkbox checked' do
      let(:is_original_default) { '1' }

      before { import }

      specify 'blank is_original on a new asserted distribution is original' do
        expect(new_ad_citation(1).is_original).to eq(true)
      end

      specify 'explicit false overrides the checkbox' do
        expect(new_ad_citation(3).is_original).to be_nil
      end

      specify 'second original citation in the file is a parse error' do
        expect(import.processed_rows[2].parse_errors).to contain_exactly(
          'Line 1 already gives the original citation for this OTU and area.'
        )
        expect(import.processed_rows[2].all_objects).to be_empty
      end

      specify 'checkbox does not add a second original to an existing asserted distribution' do
        expect(citation(6).is_original).to be_nil
        expect(import.processed_rows[6].parse_errors).to be_empty
      end
    end

    context 'create, checkbox unchecked' do
      before { import.create }

      let(:new_ad) {
        AssertedDistribution.find_by(
          asserted_distribution_object: otu, asserted_distribution_shape: ga1
        )
      }

      specify 'original citation from a later line' do
        expect(new_ad.origin_citation.source).to eq(source2)
        expect(new_ad.citations.find_by(source: source1).is_original).to be_nil
      end

      specify 'pages' do
        expect(new_ad.citations.pluck(:pages)).to contain_exactly('12', '13-14')
        expect(existing_ad.citations.find_by(source: source1).pages).to eq('5')
      end

      specify 'counts' do
        expect(import.asserted_distributions_created).to eq(2)
        expect(import.citations_created).to eq(4)
      end
    end

    context 'create, checkbox checked' do
      let(:is_original_default) { '1' }

      before { import.create }

      specify 'new asserted distribution has the line\'s citation as original' do
        ad = AssertedDistribution.find_by(
          asserted_distribution_object: otu, asserted_distribution_shape: ga1
        )
        expect(ad.origin_citation.source).to eq(source1)
        expect(ad.origin_citation.pages).to eq('12')
      end
    end
  end


  context 'is_original checkbox where no original citation exists yet' do
    # line 1: existing AD (ga 114, no original citation), blank -> original
    # line 2: new AD (ga 115), false -> not original
    # line 3: line 2's AD, blank -> original
    # line 4: new AD (ga 116), blank -> original
    # line 5: line 4's AD, blank -> not original, not an error
    let(:file_name) { 'spec/files/batch/asserted_distribution/is_original_default.tsv' }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: Rack::Test::UploadedFile.new(file_name),
      is_original_default: '1')
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:ga1) { FactoryBot.create(:valid_geographic_area, id: 114) }
    let!(:ga2) { FactoryBot.create(:valid_geographic_area, id: 115) }
    let!(:ga3) { FactoryBot.create(:valid_geographic_area, id: 116) }
    let!(:source1) { FactoryBot.create(:valid_source, id: 120) }
    let!(:source2) { FactoryBot.create(:valid_source, id: 121) }

    let!(:existing_ad) {
      ad = AssertedDistribution.create!(
        asserted_distribution_object: otu,
        asserted_distribution_shape: ga1,
        source: source2
      )
      ad.origin_citation.update!(is_original: nil)
      ad
    }

    def citation(line)
      import.processed_rows[line].objects[:citations].first
    end

    def new_ad_citation(line)
      import.processed_rows[line].objects[:asserted_distributions]
        .first.citations.first
    end

    before { import }

    specify 'existing asserted distribution without an original' do
      expect(citation(1).is_original).to eq(true)
    end

    specify 'file asserted distribution whose earlier line was not original' do
      expect(new_ad_citation(2).is_original).to be_nil
      expect(citation(3).is_original).to eq(true)
    end

    specify 'file asserted distribution whose earlier line was original' do
      expect(new_ad_citation(4).is_original).to eq(true)
      expect(citation(5).is_original).to be_nil
      expect(import.processed_rows[5].parse_errors).to be_empty
    end

    specify 'create' do
      import.create
      expect(existing_ad.reload.origin_citation.source).to eq(source1)
      expect(
        AssertedDistribution.find_by(asserted_distribution_shape: ga2)
          .origin_citation.source
      ).to eq(source2)
    end
  end


  context 'Columns that resolve to nothing' do
    # line 1: no source column filled in
    # line 2: a DOI matching no source
    # line 3: no area column filled in
    let(:file_name) { 'spec/files/batch/asserted_distribution/unresolved.tsv' }
    let(:import) { BatchLoad::Import::AssertedDistributions.new(
      project_id: project.id,
      user_id: user.id,
      file: Rack::Test::UploadedFile.new(file_name))
    }

    let!(:otu) { FactoryBot.create(:valid_otu, id: 100) }
    let!(:ga) { FactoryBot.create(:valid_geographic_area, id: 110) }
    let!(:source) { FactoryBot.create(:valid_source, id: 120) }

    before { import }

    specify 'no source' do
      expect(import.processed_rows[1].parse_errors).to contain_exactly(
        'No source could be resolved.'
      )
    end

    specify 'DOI matching no source' do
      expect(import.processed_rows[2].parse_errors).to contain_exactly(
        'No source could be resolved.'
      )
    end

    specify 'no area' do
      expect(import.processed_rows[3].parse_errors).to contain_exactly(
        'No geographic area could be resolved.'
      )
    end

    specify 'nothing is built' do
      expect(import.processed_rows.values.flat_map(&:all_objects)).to be_empty
    end
  end

end
