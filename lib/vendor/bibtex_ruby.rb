require 'csl/styles'
require 'namecase'

module Vendor
  module BibtexRuby

    TAXONWORKS_STYLE_ROOT = File.expand_path(Rails.root.to_s + '/lib/vendor/styles/')
    CSL_STYLE_ROOT = CSL::Style.root

    # Parsed styles, by name. Parsing a style is most of the cost of rendering
    # a citation, and styles are not changed by the CSL renderer.
    STYLES = {}

    STYLES_MUTEX = Mutex.new

    # @return a CSL::Style object, nil if not found
    #   Searches first through CSL/Styles, then TaxonWorks styles.
    #   Parsed once per process.
    def self.get_style(style)
      return nil if style.nil?
      style = style.to_s.sub(%r{\Ahttps?://.*/styles/}, '')

      # Also serializes the swap of CSL::Style.root in load_style
      STYLES_MUTEX.synchronize do
        return STYLES[style] if STYLES.key?(style)

        s = load_style(style)
        STYLES[style] = s unless s.nil? # unknown names are not cached
        s
      end
    end

    # @return [CSL::Locale] the default (en-US) locale, parsed once per process.
    #   Locales are not changed by the CSL renderer.
    def self.locale
      @locale ||= CSL::Locale.load
    end

    def self.load_style(style)
      begin
        if s = CSL::Style.load(style)
          return s
        end
      rescue CSL::ParseError
      end

      toggle_style_root # set to TaxonWorks path

      begin
        if s = CSL::Style.load(style)
          return s
        end
      rescue CSL::ParseError
        return nil
      ensure
        toggle_style_root # set it back to rubygems
      end
    end

    private_class_method :load_style

    def self.namecase_bibtex_entry(bibtex_entry)
      bibtex_entry.parse_names
      bibtex_entry.names.each do |n|
        n.first = NameCase(n.first) if n.first
        n.last = NameCase(n.last) if n.last
        n.prefix = NameCase(n.prefix) if n.prefix
        n.suffix = NameCase(n.suffix) if n.suffix
      end
      bibtex_entry
    end

    def self.bibliography(sources)
      b = BibTeX::Bibliography.new
      sources.each do |s|
        next unless s.is_bibtex?
        e = s.to_bibtex
        e.year = '0000' if (e.year.nil? || e.year == '')
        b.add(e)
      end
      b
    end

    # @return [Array]
    #   of styled sources. Allows and annotates non-BibTeX sources to be passed. 
    def self.styled(sources = [], style_id = 'http://www.zotero.org/styles/vancouver')
      return [] if get_style(style_id).nil?
      r = []
      sources.each do |s|
        if s.type == 'Source::Bibtex'
          r.push s.render_with_style(style_id)
        elsif s.type == 'Source::Verbatim'
          r.push '!!Verbatim!!: ' + s.cached
        else # Source::Human
          r.push '!!People!!: ' + s.cached
        end
      end
      r.sort
    end

    private

    def self.toggle_style_root
      if CSL::Style.root == CSL_STYLE_ROOT
        CSL::Style.root = TAXONWORKS_STYLE_ROOT
      else
        CSL::Style.root = CSL_STYLE_ROOT
      end
    end

  end
end
