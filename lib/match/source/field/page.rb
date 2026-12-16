module Match
  module Source
    class Field

      # The page: the row's first page against the Source's pages. Pages are
      # free text (`i, v-vii, 19, 77-100, plate 4`), so the row's page agrees
      # when it's any of the pages, or within any of the ranges, read from
      # them (Utilities::Bibliography.page_ranges): the Source's first page
      # (`149` of `149-158`), or a page within it, as a catalog cites the
      # page a name is on (`152`), not the first page of the work.
      class Page < Field

        # Source pages with no page number read from them (`i-iv`,
        # `plate 4`) aren't compared.
        def compare(row, source)
          ranges = source_page_ranges(source)
          {
            page_match: (row.first_page && ranges.any?) ?
              ranges.any? { |r| r.cover?(row.first_page.to_i) } : nil
          }
        end

        def score(c)
          c[:page_match] ? 1.0 : 0.0
        end

        def agrees?(c)
          c[:page_match] == true
        end

        def check(c, _input, options)
          equality_check(c[:page_match], options.require_page)
        end

        private

        # Sources repeat across rows; read each one's pages once.
        def source_page_ranges(source)
          @page_ranges ||= {}
          @page_ranges[source.id] ||=
            ::Utilities::Bibliography.page_ranges(source.pages)
        end

      end
    end
  end
end
