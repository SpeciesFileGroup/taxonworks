# Occurrences, in all projects, whose collector, georeferencer or determiner
# roles use this agent.
module Shared::DwcRoleAgent
  extend ActiveSupport::Concern

  include Shared::DwcOccurrenceHooks

  def dwc_occurrences
    Shared::DwcRoleAgent.occurrences_for(self)
  end

  # TODO: replace this with the DwcOccurrence filter, whose `person_id` facet
  # already finds the same occurrences for a person. The filters first need to:
  # - search by organization (CollectionObject, FieldOccurrence, DwcOccurrence)
  # - search all projects, including in the filters they build internally
  def self.occurrences_for(agent)
    events = agent.roles.where(type: 'Collector', role_object_type: 'CollectingEvent').select(:role_object_id)
    georeferenced_events = Georeference.where(id: agent.roles.where(type: 'Georeferencer', role_object_type: 'Georeference').select(:role_object_id)).select(:collecting_event_id)
    determinations = TaxonDetermination.where(id: agent.roles.where(type: 'Determiner', role_object_type: 'TaxonDetermination').select(:role_object_id))

    # Unions ids, one query per role: with `.or` instead, Postgres can't use the
    # indexes on `collecting_event_id` and `id`, and reads all of the `model` table.
    dwc_ids = [CollectionObject, FieldOccurrence].map do |model|
      determined_ids = determinations.where(taxon_determination_object_type: model.name).select(:taxon_determination_object_id)

      object_ids = [
        model.where(collecting_event_id: events),
        model.where(collecting_event_id: georeferenced_events),
        model.where(id: determined_ids)
      ].map { |q| q.select(:id).to_sql }.join(' UNION ')

      DwcOccurrence
        .where(dwc_occurrence_object_type: model.name)
        .where("dwc_occurrences.dwc_occurrence_object_id IN (#{object_ids})")
        .select(:id)
        .to_sql
    end

    # The two models' DwcOccurrences are disjoint, so they need no de-duplication.
    DwcOccurrence.where("dwc_occurrences.id IN (#{dwc_ids.join(' UNION ALL ')})")
  end
end
