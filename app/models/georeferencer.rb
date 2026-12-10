# The (Role) person who created the georeference record.
class Georeferencer  < Role::ProjectRole

  include Shared::DwcOccurrenceHooks

  def dwc_occurrences
    role_object&.dwc_occurrences || ::DwcOccurrence.none
  end

  def self.human_name
    'Georeferencer'
  end

  def year_active_year
    role_object.year_georeferenced
  end

end

