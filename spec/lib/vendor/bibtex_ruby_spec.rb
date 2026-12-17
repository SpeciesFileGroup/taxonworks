require 'rails_helper'

describe Vendor::BibtexRuby, type: :model do

  context '.get_style' do
    specify 'loads the TaxonWorks style' do
      expect(Vendor::BibtexRuby.get_style('taxonworks')).to be_a(CSL::Style)
    end

    specify 'loads a csl-styles style' do
      expect(Vendor::BibtexRuby.get_style('neurospine')).to be_a(CSL::Style)
    end

    specify 'accepts a style URL' do
      expect(Vendor::BibtexRuby.get_style('http://www.zotero.org/styles/neurospine')).to equal(Vendor::BibtexRuby.get_style('neurospine'))
    end

    specify 'parses a style once' do
      expect(Vendor::BibtexRuby.get_style('taxonworks')).to equal(Vendor::BibtexRuby.get_style('taxonworks'))
    end

    specify 'is nil for an unknown style' do
      expect(Vendor::BibtexRuby.get_style('not-a-style-xyz')).to be_nil
    end

    specify 'does not cache unknown styles' do
      Vendor::BibtexRuby.get_style('not-a-style-xyz')
      expect(Vendor::BibtexRuby::STYLES).not_to have_key('not-a-style-xyz')
    end

    specify 'is nil for nil' do
      expect(Vendor::BibtexRuby.get_style(nil)).to be_nil
    end

    specify 'leaves the csl-styles root in place' do
      Vendor::BibtexRuby.get_style('not-a-style-xyz')
      expect(CSL::Style.root).to eq(Vendor::BibtexRuby::CSL_STYLE_ROOT)
    end
  end

  context '.locale' do
    specify 'is the default (en-US) locale' do
      expect(Vendor::BibtexRuby.locale.to_s).to eq(CSL::Locale.load.to_s)
    end

    specify 'parses the locale once' do
      expect(Vendor::BibtexRuby.locale).to equal(Vendor::BibtexRuby.locale)
    end
  end

  context 'rendering with the cached style and locale' do
    let(:source) { FactoryBot.create(:valid_source_bibtex, year: 1850, author: 'Smith, J. and Jones, K.', journal: 'J. Test', volume: '3', pages: '1-10') }

    def uncached(source, style, format)
      cp = CiteProc::Processor.new(style: CSL::Style.load(style_path(style)), locale: CSL::Locale.load, format:)
      cp.import([source.to_citeproc])
      cp.render(:bibliography, id: cp.items.keys.first).first.strip
    end

    def style_path(style)
      style == 'taxonworks' ? File.join(Vendor::BibtexRuby::TAXONWORKS_STYLE_ROOT, 'taxonworks.csl') : style
    end

    specify 'html matches a freshly parsed style and locale' do
      expect(source.render_with_style('taxonworks', 'html')).to eq(uncached(source, 'taxonworks', 'html'))
    end

    specify 'text matches a freshly parsed style and locale' do
      expect(source.render_with_style('neurospine', 'text')).to eq(uncached(source, 'neurospine', 'text'))
    end

    specify 'renders without parsing the style or locale again' do
      source.render_with_style('taxonworks', 'html')
      expect(CSL::Style).not_to receive(:load)
      expect(CSL::Locale).not_to receive(:load)
      source.render_with_style('taxonworks', 'html')
    end
  end
end
