require 'rails_helper'

describe Utilities::Bibliography do
  let(:b) { Utilities::Bibliography }

  context 'YEAR_SUFFIX, as stored' do
    %w{a B ab AA}.each do |suffix|
      specify suffix do
        expect(suffix).to match(/\A#{b::YEAR_SUFFIX}\z/)
      end
    end
  end

  context 'YEAR_WITH_SUFFIX, in running text' do
    {
      'Smith 1936a. Title' => ['1936', 'a'],
      'Smith 1936A. Title' => ['1936', 'A'],
      'Smith 1936ab. Title' => ['1936', 'ab'],
      'Smith (1936 b) Title' => ['1936', 'b'],
      'Smith 2001, Title' => ['2001', nil],
      'Smith 1990 A new species' => ['1990', nil],
      'Smith 1990 Annales' => ['1990', nil],
      'Smith 1990 bc' => ['1990', nil],
      'Smith 1499' => nil,
      'Smith 2100' => nil,
      'Smith 12001' => nil
    }.each do |text, captures|
      specify text do
        m = text.match(b::YEAR_WITH_SUFFIX)
        expect(m && [m[1], m[2]&.strip]).to eq(captures)
      end
    end
  end

  context '.volume_number' do
    {
      '96' => '96',
      '96(2)' => '96',
      ' 96 (2)' => '96',
      '10(2):149-158' => '10',
      'Vol. 10' => '10',
      'Volume 10 (2)' => '10',
      '36A' => '36A',
      '' => nil,
      nil => nil
    }.each do |value, number|
      specify value.inspect do
        expect(b.volume_number(value)).to eq(number)
      end
    end
  end

  context '.first_page' do
    {
      '149-158' => '149',
      'p. 5' => '5',
      'xii + 248 pp.' => '248',
      'i-iv' => nil,
      nil => nil
    }.each do |value, page|
      specify value.inspect do
        expect(b.first_page(value)).to eq(page)
      end
    end
  end

  context '.page_ranges' do
    {
      '149-158' => [149..158],
      '149 – 158' => [149..158],
      'p. 5' => [5..5],
      'pp. 20–34' => [20..34],
      'i, v-vii, 19, 77-100, plate 4' => [19..19, 77..100],
      '219-73, pls.XV-XVI' => [219..273],
      '1-12, figs. 3-5, pl. 2, map 1, tab. 4' => [1..12],
      '33--58' => [33..58],
      '47-52, 23 pls.' => [47..52],
      '63-90, 1 fig.' => [63..90],
      '2735 pp., 1217 text figs.' => [1..2735],
      '3166.1-3166.7' => [3166..3166],
      'pp.20-34' => [20..34],
      'xii + 248 pp.' => [1..248],
      'e0232821: 17 pages' => [1..17],
      '232-57' => [232..257],
      '37-8' => [37..38],
      '1126-9' => [1126..1129],
      '341-4, 361-4' => [341..344, 361..364],
      '277-91, 352-65' => [277..291, 352..365],
      '274-175' => [],
      '277-29' => [],
      'e1000821, 1-9' => [1..9],
      'e14793' => [],
      'e02104-18' => [],
      'i-iv' => [],
      'plate 4' => [],
      '' => [],
      nil => []
    }.each do |value, ranges|
      specify value.inspect do
        expect(b.page_ranges(value)).to eq(ranges)
      end
    end
  end

  specify 'VOLUME_PAGES_PATTERNS capture volume, then first page' do
    m = b::VOLUME_PAGES_PATTERNS.lazy.filter_map { |p| 'Journal, 58(3), 529–536.'.match(p) }.first
    expect(m.captures).to eq(['58', '529'])
  end
end
