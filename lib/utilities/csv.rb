module Utilities::CSV

  # The most text parse_delimited and parse_lines read, in bytes: input a
  # user loads into a task (see Tasks::Shared::DelimitedTextController).
  MAX_BYTES = 50 * 1024 * 1024

  # Text over MAX_BYTES, refused unread.
  class TooLarge < StandardError; end

  # Parses a table pasted or loaded by a user: CSV, or TSV when the header
  # line has a tab. The first non-blank line is the header row. Quoted
  # fields may contain delimiters, doubled quotes, and newlines; a quote
  # inside an unquoted field is kept as is.
  #
  # Headers and values are trimmed, a row missing trailing fields has them
  # empty, and fields beyond the headers are dropped. Blank rows after the
  # header row are kept, so that rows line up with the input's lines;
  # trailing ones, and blank lines above the header row, aren't.
  #
  # @param text [String] at most MAX_BYTES
  # @param max_rows [Integer, nil] read no more rows than this (the text
  #   past them isn't read, beyond finding whether there are more)
  # @return [Hash]
  #   headers: [String]
  #   rows: [{ header => value }]; for repeated headers the last one's value
  #   more: whether there are rows past max_rows
  # @raise [CSV::MalformedCSVError] e.g. on an unclosed quote
  # @raise [TooLarge] for text over MAX_BYTES
  def self.parse_delimited(text, max_rows: nil)
    text = readable(text)
    header_line = text.each_line.find { |l| !l.strip.empty? } || ''
    col_sep = header_line.include?("\t") ? "\t" : ','
    blank = ->(fields) { fields.all?(&:empty?) }

    headers = nil
    csv = ::CSV.new(text, col_sep:, liberal_parsing: true).each
    records, more = read(csv, max_rows:, blank:) { |fields|
      next :skip if headers.nil? && blank.(fields) # above the header row

      if headers.nil?
        headers = fields
        next :skip
      end
    }

    return { headers: [], rows: [], more: false } if headers.nil?

    rows = records.map { |fields|
      headers.each_with_index.to_h { |h, i| [h, fields[i] || ''] }
    }

    { headers:, rows:, more: }
  end

  # Parses one value per line with no header row, e.g. citations pasted
  # one per line, or a one column CSV a spreadsheet saved, so commas and
  # tabs are part of the value. A line that starts with a quote is a quoted
  # value (its quotes removed, doubled quotes undone) when the quote closes
  # at the end of a line, that one or a later one (a spreadsheet cell may
  # contain newlines); otherwise, as any other quote, it's kept as is and
  # the line is read alone (`"Title" Smith 1990`, an unbalanced `"`).
  #
  # Values are trimmed. Blank lines are kept, so that values line up with
  # the input's lines (a pasted spreadsheet column may start with empty
  # cells); trailing ones aren't.
  #
  # @param text [String] at most MAX_BYTES
  # @param max_rows [Integer, nil] read no more lines than this (see
  #   parse_delimited)
  # @return [Hash]
  #   lines: [String]
  #   more: whether there are lines past max_rows
  # @raise [TooLarge] for text over MAX_BYTES
  def self.parse_lines(text, max_rows: nil)
    values = Enumerator.new { |y| each_line_value(readable(text)) { |v| y << [v] } }
    records, more = read(
      values, max_rows:, blank: ->(fields) { fields.first.to_s.strip.empty? }
    )

    { lines: records.map(&:first), more: }
  end

  # Yields each value of parse_lines' text, see there.
  def self.each_line_value(text)
    lines = text.split(/\r\n|\r|\n/, -1)
    i = 0
    while i < lines.size
      value, i_next = quoted_value(lines, i) if lines[i].lstrip.start_with?('"')
      if value
        yield value
        i = i_next
      else
        yield lines[i]
        i += 1
      end
      value = nil
    end
  end
  private_class_method :each_line_value

  # @return [Array, nil] [the value, the index of the line after it] when
  #   lines[i] starts a quoted value that closes at the end of a line; nil
  #   otherwise
  def self.quoted_value(lines, i)
    value = +''
    scanner = ::StringScanner.new(lines[i].lstrip[1..])
    loop do
      while (chunk = scanner.scan_until(/"/))
        value << chunk.chop
        if scanner.peek(1) == '"' # a doubled quote
          value << '"'
          scanner.pos += 1
        else
          # The closing quote: the value ends the line, or this isn't one.
          return scanner.rest.strip.empty? ? [value, i + 1] : nil
        end
      end
      value << scanner.rest
      i += 1
      return nil if i >= lines.size

      value << "\n"
      scanner = ::StringScanner.new(lines[i])
    end
  end
  private_class_method :quoted_value

  # @return [String] text without a leading byte order mark
  # @raise [TooLarge] for text over MAX_BYTES
  def self.readable(text)
    raise TooLarge if text.bytesize > MAX_BYTES

    text.delete_prefix("\uFEFF")
  end
  private_class_method :readable

  # The records of text, fields trimmed, trailing blank ones dropped, at
  # most max_rows of them; reading stops at the first non-blank record past
  # them.
  # @param records_of_text [Enumerator] each record's fields
  # @yield [fields] each record before it's kept; :skip to drop it (e.g. a
  #   header row)
  # @return [Array] [records, more]: more is whether a non-blank record
  #   follows the last one kept
  def self.read(records_of_text, max_rows:, blank:)
    records = []
    more = false

    records_of_text.each do |fields|
      fields = fields.map { |f| f.to_s.strip }
      next if block_given? && yield(fields) == :skip

      if max_rows && records.size >= max_rows
        next if blank.(fields) # trailing, unless something follows

        more = true
        break
      end

      records << fields
    end

    # Blank records before more aren't trailing.
    records.pop while !more && records.any? && blank.(records.last)

    [records, more]
  end
  private_class_method :read

  # A dirt simple CSV dump to STDOUT, tab separators. Takes an
  # array of AR instances.
  # TODO:
  #   - validate object collection is uniformly classed (all the same)
  # @param objects [Array]
  # @param options [Hash]
  def self.to_csv(objects, options = {col_sep: "\t", headers: true, encoding: 'UTF-8'})
    return if objects.size == 0
    column_names = objects.first.class.column_names
    string       = CSV.generate(options) do |csv|
      csv << column_names
      objects.each do |o|
        csv << o.attributes.values_at(*column_names)
      end
    end
    puts string
  end
end
