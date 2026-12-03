require 'rails_helper'

describe Utilities::CSV do

  describe '.parse_delimited' do
    def parse(text) = Utilities::CSV.parse_delimited(text)

    specify 'comma separated, with a header row' do
      expect(parse("a,b\n1,2\n3,4")).to eq(
        headers: %w{a b},
        rows: [{'a' => '1', 'b' => '2'}, {'a' => '3', 'b' => '4'}],
        more: false
      )
    end

    specify 'tab separated when the header line has a tab' do
      expect(parse("a\tb\n1, 2\t3")).to eq(
        headers: %w{a b},
        rows: [{'a' => '1, 2', 'b' => '3'}],
        more: false
      )
    end

    specify 'quoted fields may contain delimiters, doubled quotes, and newlines' do
      expect(parse(%Q{a,b\n"Smith, J.","say ""hi""\nthere"}))
        .to eq(headers: %w{a b}, rows: [{'a' => 'Smith, J.', 'b' => "say \"hi\"\nthere"}], more: false)
    end

    specify 'a quote inside an unquoted field is kept' do
      expect(parse(%Q{a\tb\nSmith "Jr" 1990\tx})[:rows])
        .to eq([{'a' => 'Smith "Jr" 1990', 'b' => 'x'}])
    end

    specify 'CRLF line endings' do
      expect(parse("a,b\r\n1,2\r\n")[:rows]).to eq([{'a' => '1', 'b' => '2'}])
    end

    specify 'a leading byte order mark is dropped' do
      expect(parse("\uFEFFa,b\n1,2")[:headers]).to eq(%w{a b})
    end

    specify 'headers and values are trimmed' do
      expect(parse(" a , b \n 1 , 2 ")).to eq(headers: %w{a b}, rows: [{'a' => '1', 'b' => '2'}], more: false)
    end

    specify 'a short row has empty values, a long row its extra fields dropped' do
      expect(parse("a,b\n1\n2,3,4")[:rows])
        .to eq([{'a' => '1', 'b' => ''}, {'a' => '2', 'b' => '3'}])
    end

    specify 'blank rows right after the header row are kept' do
      expect(parse("a,b\n\n\n1,2")[:rows])
        .to eq([{'a' => '', 'b' => ''}, {'a' => '', 'b' => ''}, {'a' => '1', 'b' => '2'}])
    end

    specify 'blank lines above the header row are skipped, blank rows between rows kept, trailing ones dropped' do
      expect(parse("\n\na,b\n1,2\n\n,\n3,4\n\n\n")[:rows]).to eq([
        {'a' => '1', 'b' => '2'},
        {'a' => '', 'b' => ''},
        {'a' => '', 'b' => ''},
        {'a' => '3', 'b' => '4'}
      ])
    end

    specify 'empty or blank text' do
      expect(parse('')).to eq(headers: [], rows: [], more: false)
      expect(parse(" \n\n")).to eq(headers: [], rows: [], more: false)
    end

    specify 'a header row alone' do
      expect(parse("a,b\n")).to eq(headers: %w{a b}, rows: [], more: false)
    end

    specify 'an unclosed quote raises' do
      expect { parse(%Q{a,b\n"1,2\n3,4}) }.to raise_error(CSV::MalformedCSVError)
    end

    context 'with max_rows' do
      def parse(text, max_rows:) = Utilities::CSV.parse_delimited(text, max_rows:)

      specify 'reads no more rows, and says whether there are more' do
        expect(parse("a\n1\n2\n3", max_rows: 2)).to eq(
          headers: %w{a}, rows: [{'a' => '1'}, {'a' => '2'}], more: true
        )
      end

      specify 'no more when there are exactly that many' do
        expect(parse("a\n1\n2", max_rows: 2)[:more]).to be(false)
      end

      specify 'trailing blank rows aren\'t more' do
        expect(parse("a\n1\n2\n\n,\n", max_rows: 2)[:more]).to be(false)
      end

      specify 'blank rows before more are kept, as rows' do
        expect(parse("a\n1\n\n\n2", max_rows: 2)).to eq(
          headers: %w{a}, rows: [{'a' => '1'}, {'a' => ''}], more: true
        )
      end

      specify 'stops reading at the first row past them' do
        expect(parse(%Q{a\n1\n2\n3\n"unclosed}, max_rows: 2)[:more]).to be(true)
      end
    end
  end

  describe '.parse_lines' do
    def parse(text) = Utilities::CSV.parse_lines(text)[:lines]

    specify 'one value per line, commas and tabs included' do
      expect(parse("Smith, J. 1990\tx\nJones, K. 1991"))
        .to eq(["Smith, J. 1990\tx", 'Jones, K. 1991'])
    end

    specify 'quotes around a value are removed, doubled quotes undone' do
      expect(parse(%Q{"Smith, J. 1990, ""Title"""})).to eq(['Smith, J. 1990, "Title"'])
    end

    specify 'a quoted value may contain newlines' do
      expect(parse(%Q{"Smith, J.\n1990"\nJones})).to eq(["Smith, J.\n1990", 'Jones'])
    end

    specify 'a quote inside an unquoted value is kept' do
      expect(parse(%Q{Smith, J. 1990 "Title"\n"Title" Smith 1990}))
        .to eq(['Smith, J. 1990 "Title"', '"Title" Smith 1990'])
    end

    specify 'blank lines are kept, except trailing ones' do
      expect(parse("\n \na\n\nb\n\n \n")).to eq(['', '', 'a', '', 'b'])
    end

    context 'with max_rows' do
      def parse_with(text, max_rows:) = Utilities::CSV.parse_lines(text, max_rows:)

      specify 'reads no more lines, and says whether there are more' do
        expect(parse_with("a\nb\nc", max_rows: 2)).to eq(lines: %w{a b}, more: true)
      end

      specify 'trailing blank lines aren\'t more' do
        expect(parse_with("a\nb\n\n \n", max_rows: 2)).to eq(lines: %w{a b}, more: false)
      end

      specify 'stops reading at the first line past them' do
        expect(parse_with(%Q{a\nb\nc\n"unclosed}, max_rows: 2)[:more]).to be(true)
      end
    end

    specify 'values are trimmed' do
      expect(parse("  a  \r\n b ")).to eq(%w{a b})
    end

    specify 'a leading byte order mark is dropped' do
      expect(parse("\uFEFFa\nb")).to eq(%w{a b})
    end

    specify 'empty or blank text' do
      expect(parse('')).to eq([])
      expect(parse(" \n\n")).to eq([])
    end

    specify 'any line ending' do
      expect(parse("a\rb\r\nc\nd")).to eq(%w{a b c d})
    end

    specify 'a quoted value with accented letters' do
      expect(parse(%Q{"Müller, ""Révision""\nété"\nb})).to eq([%Q{Müller, "Révision"\nété}, 'b'])
    end

    specify 'a line with an unclosed quote is read as written' do
      expect(parse(%Q{"Smith, J. 1990\nJones})).to eq(['"Smith, J. 1990', 'Jones'])
    end

    # A later quote doesn't close it: lines aren't joined.
    specify 'a quote that doesn\'t close at the end of a line opens no value' do
      expect(parse(%Q{"Smith (1990) Title\nJones (1991) "Fleas" 3\nBrown}))
        .to eq(['"Smith (1990) Title', 'Jones (1991) "Fleas" 3', 'Brown'])
    end
  end

  # Both parsers read at most MAX_BYTES of text.
  describe 'MAX_BYTES' do
    before { stub_const('Utilities::CSV::MAX_BYTES', 10) }

    specify 'longer text is refused, unread' do
      expect(::CSV).not_to receive(:new)
      expect { Utilities::CSV.parse_delimited("a\n#{'x' * 10}") }.to raise_error(Utilities::CSV::TooLarge)
      expect { Utilities::CSV.parse_lines('x' * 11) }.to raise_error(Utilities::CSV::TooLarge)
    end

    specify 'counted in bytes, not characters' do
      expect { Utilities::CSV.parse_lines('é' * 6) }.to raise_error(Utilities::CSV::TooLarge)
    end

    specify 'text of MAX_BYTES is read' do
      expect(Utilities::CSV.parse_lines('x' * 10)[:lines]).to eq(['x' * 10])
    end
  end

end
