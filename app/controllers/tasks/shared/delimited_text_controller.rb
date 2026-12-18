# Parses text a user pasted or loaded into a task (see Utilities::CSV), so
# that tasks don't each parse it in the browser.
#
# Text is at most Utilities::CSV::MAX_BYTES, and a task can ask for no
# more rows than it uses (max_rows). Request bodies far larger are the
# proxy's to refuse.
class Tasks::Shared::DelimitedTextController < ApplicationController
  include TaskControllerConfiguration

  # The body is the text; nothing to wrap.
  wrap_parameters false

  before_action :require_text

  rescue_from CSV::MalformedCSVError do |e|
    render json: { base: ["The text couldn't be read: #{e.message}"] },
      status: :unprocessable_content
  end

  rescue_from Utilities::CSV::TooLarge do
    render json: { base: [self.class.too_large_message] }, status: :content_too_large
  end

  # @return [String] why text over Utilities::CSV::MAX_BYTES is refused
  def self.too_large_message
    'The text is over ' \
      "#{ActiveSupport::NumberHelper.number_to_human_size(Utilities::CSV::MAX_BYTES)}; " \
      'split it into smaller parts.'
  end

  # POST /tasks/shared/delimited_text/parse.json
  #   delimited_text: CSV or TSV, header row first
  #   max_rows: optional, the most rows wanted
  # @return { headers: [String], rows: [{ header => value }], more: Boolean }
  def parse
    render json: Utilities::CSV.parse_delimited(params[:delimited_text], max_rows:)
  end

  # POST /tasks/shared/delimited_text/parse_lines.json
  #   delimited_text: one value per line, no header row
  #   max_rows: optional, the most lines wanted
  # @return { lines: [String], more: Boolean }
  def parse_lines
    render json: Utilities::CSV.parse_lines(params[:delimited_text], max_rows:)
  end

  private

  # Both actions answer 422 with `base` errors when there's no text, or it
  # can't be read, and 413 when it's too large.
  def require_text
    return if params[:delimited_text].is_a?(String)

    render json: { base: ['No text to read.'] }, status: :unprocessable_content
  end

  # @return [Integer, nil] a positive max_rows param; anything else is
  # ignored
  def max_rows
    n = Integer(params[:max_rows].to_s, 10, exception: false)
    n&.positive? ? n : nil
  end
end
