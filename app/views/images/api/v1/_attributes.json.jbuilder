json.extract! image, :id, :height, :width, :pixels_to_centimeter
json.image_file_fingerprint image.sha
json.image_file_file_name image.image_file.filename.to_s
json.image_file_file_size image.image_file.byte_size
json.original Shared::Api.image_link(image, raise_on_no_token: false)
json.thumb Shared::Api.image_link(image, size: :thumb, raise_on_no_token: false)
json.medium Shared::Api.image_link(image, size: :medium, raise_on_no_token: false)
json.content_type image.image_file.content_type
json.original_png original_as_scaled_png_via_api(image)
json.as_png original_as_png_via_api(image)

if extend_response_with('notes')
  json.notes image.notes.each do |n|
    json.text n.text
  end
end
