json.extract! georeference, :id, :geographic_item_id, :collecting_event_id,  :type,
  :error_radius, :error_depth, :error_geographic_item_id,
  :position, :is_public, :api_request,
  :year_georeferenced, :month_georeferenced, :day_georeferenced,
  :created_by_id, :updated_by_id, :project_id, :created_at, :updated_at

json.partial! '/shared/data/all/metadata', object: georeference

json.geo_json georeference.to_geo_json_feature # check this

json.has_error_polygon georeference.error_geographic_item.present?
json.inferred_error_radius georeference.error_geographic_item&.radius

if extend_response_with('roles')
  json.georeferencer_roles do
    json.array! georeference.georeferencer_roles.order(:position).each do |role|
      json.extract! role, :id, :position, :type
      json.person do
        json.partial! '/people/base_attributes', person: role.person
      end
    end
  end
end
