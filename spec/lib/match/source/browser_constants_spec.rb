require 'rails_helper'

# The Match sources task's JavaScript keeps copies of server limits and
# choices; these keep the copies in step with the server.
describe 'Match sources task constants' do
  def js(path)
    Rails.root.join('app/javascript/vue', path).read
  end

  # The value of `export const NAME = ...`: an integer or a product of them.
  def js_number(source, name)
    expr = source[/export const #{name} = ([\d\s*]+)$/, 1]
    raise "#{name} not found" if expr.nil?

    expr.split('*').map { |n| Integer(n.strip) }.inject(:*)
  end

  # The string values of `export const NAME = { KEY: 'value', ... }`.
  def js_values(source, name)
    body = source[/export const #{name} = \{(.*?)\n\}/m, 1]
    raise "#{name} not found" if body.nil?

    body.scan(/^\s+\w+: '([^']+)'/).flatten
  end

  let(:constants) { js('tasks/sources/match/constants.js') }

  specify 'limits' do
    expect(js_number(constants, 'MAX_AUTHOR_EDITS')).to eq(Match::Source::Field::Authors::MAX_EDITS)
    expect(js_number(constants, 'MAX_YEAR_TOLERANCE')).to eq(Match::Source::Options::MAX_YEAR_TOLERANCE)
    expect(js_number(constants, 'CHUNK_SIZE')).to be <= SourcesController::MATCH_ROWS_LIMIT
    expect(js_number(constants, 'MAX_FIELD_LENGTH')).to eq(Match::Source::InputRow::MAX_LENGTH)
    expect(js_number(js('routes/endpoints/DelimitedText.js'), 'DELIMITED_TEXT_MAX_BYTES'))
      .to eq(Utilities::CSV::MAX_BYTES)
  end

  specify 'choices' do
    expect(js_values(constants, 'AUTHOR_SCOPE')).to match_array(Match::Source::Options::AUTHOR_SCOPES)
    expect(js_values(constants, 'AUTHOR_MATCHING')).to match_array(Match::Source::Options::AUTHOR_MATCHINGS)
    expect(js_values(constants, 'FIELD')).to match_array(Match::Source::Candidates::INPUT_KEYS.map(&:to_s))
  end

  specify 'compared fields' do
    keys = constants.scan(/\{ key: '(\w+)', label:/).flatten
    expect(keys).to match_array(Match::Source::Evaluation::FIELDS.map { |f| f.key.to_s })
  end
end
