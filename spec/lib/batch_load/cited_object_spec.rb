require 'rails_helper'

describe BatchLoad::CitedObject, type: :model do
  let(:source1) { FactoryBot.create(:valid_source) }
  let(:source2) { FactoryBot.create(:valid_source) }
  let(:source3) { FactoryBot.create(:valid_source) }

  context 'no existing object' do
    let(:cited) { BatchLoad::CitedObject.new(nil) }

    specify 'a source is not cited, and there is no original' do
      expect(cited.cited_by(source1)).to be_nil
      expect(cited.original_by).to be_nil
    end

    specify 'records citing lines' do
      cited.cite(3, source1, is_original: false)
      cited.cite(5, source2, is_original: true)
      expect(cited.cited_by(source1)).to eq(3)
      expect(cited.cited_by(source2)).to eq(5)
      expect(cited.original_by).to eq(5)
    end
  end

  context 'existing object' do
    let(:asserted_distribution) {
      # source: builds the origin citation, so is_original: true
      ad = FactoryBot.create(:valid_asserted_distribution, source: source1)
      ad.citations.create!(source: source2, pages: '12')
      ad
    }
    let(:cited) { BatchLoad::CitedObject.new(asserted_distribution) }

    specify 'sources cited in the database, with or without pages' do
      expect(cited.cited_by(source1)).to eq(BatchLoad::CitedObject::DATABASE)
      expect(cited.cited_by(source2)).to eq(BatchLoad::CitedObject::DATABASE)
      expect(cited.cited_by(source3)).to be_nil
    end

    specify 'original citation in the database' do
      expect(cited.original_by).to eq(BatchLoad::CitedObject::DATABASE)
    end

    specify 'non-original database citations' do
      asserted_distribution.origin_citation.update!(is_original: nil)
      expect(BatchLoad::CitedObject.new(asserted_distribution.reload).original_by).to be_nil
    end
  end
end
