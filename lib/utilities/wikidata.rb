# Code in this module was largely written by Claude (Anthropic).
require 'faraday'

module Utilities

  # Minimal, Rails-agnostic access to the Wikidata Action API via Faraday.
  # See https://www.wikidata.org/w/api.php?action=help&modules=wbgetentities
  module Wikidata

    API_URL = 'https://www.wikidata.org/w/api.php'.freeze

    # Wikimedia asks automated clients to send a descriptive User-Agent.
    USER_AGENT = 'TaxonWorks (https://taxonworks.org)'.freeze

    # Seconds before a request to Wikidata is abandoned.
    TIMEOUT = 10

    # Maximum ids per wbgetentities request (for non-bot clients).
    MAX_IDS = 50

    # @param ids [String, Array<String>] Wikidata entity ids, e.g. 'Q42', ['Q42', 'P31']
    # @return [Hash{String => Hash}] entities that exist, keyed by id; missing ids are omitted
    # @raise [ArgumentError] if more than MAX_IDS ids are requested
    # @raise [Faraday::Error] if Wikidata can not be reached, times out, or returns an HTTP error
    def self.entities(ids)
      ids = Array(ids).map { |i| i.to_s.strip }.reject(&:empty?).uniq
      return {} if ids.empty?
      raise ArgumentError, "At most #{MAX_IDS} ids may be requested at once." if ids.size > MAX_IDS

      response = connection.get('', {
        action: 'wbgetentities',
        format: 'json',
        ids: ids.join('|'),
        sites: 'enwiki'
      })

      found = response.body.is_a?(Hash) ? response.body['entities'] : nil
      return {} unless found.is_a?(Hash)

      found.select { |_id, e| e.is_a?(Hash) && !e.key?('missing') }
    end

    # @param identifier [String] a Wikidata entity id, e.g. 'Q42' or 'P31'
    # @return [Boolean] true if Wikidata has a (non-missing) entity for the identifier
    # @raise [Faraday::Error] see .entities
    def self.exists?(identifier)
      !entities(identifier).empty?
    end

    # @return [Faraday::Connection]
    def self.connection
      Faraday.new(
        url: API_URL,
        headers: { 'User-Agent' => USER_AGENT },
        request: { timeout: TIMEOUT, open_timeout: TIMEOUT }
      ) do |f|
        f.response :raise_error
        f.response :json, content_type: /\bjson$/
      end
    end
  end
end
