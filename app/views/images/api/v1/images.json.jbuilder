json.array! @images do |i|
  json.id i.id
  json.image_file_fingerprint i.sha

  json.original Shared::Api.image_link(i, raise_on_no_token: false)
  json.thumb Shared::Api.image_link(i, size: :thumb, raise_on_no_token: false)
  json.medium Shared::Api.image_link(i, size: :medium, raise_on_no_token: false)

  if extend_response_with('depictions')
    json.depictions i.depictions do |d|
      json.extract! d, :caption, :figure_label, :depiction_object_type, :depiction_object_id
      json.label label_for_depiction(d)
    end
  end

  if extend_response_with('attribution')
    json.attribution do
      json.label label_for_attribution(i.attribution)
    end
  end

  if extend_response_with('source')
    json.partial! '/sources/api/v1/brief', source: i.source
  end

end
