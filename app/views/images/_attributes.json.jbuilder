json.id image.id
json.width image.width
json.height image.height
json.content_type image.image_file.content_type
json.size image.image_file.byte_size
json.pixels_to_centimeter image.pixels_to_centimeter

json.partial! '/shared/data/all/metadata', object: image

json.image_file_url image_file_url(image)
json.image_display_url image_display_url(image)
json.image_original_filename image.image_file.filename.to_s
json.original_png original_as_scaled_png_via_api(image, api: false)
json.as_png original_as_png_via_api(image, api: false)

json.alternatives do
  [:medium, :thumb].each do |size|
    json.set! size do
      json.width image.variant_dimensions(size)&.first
      json.height image.variant_dimensions(size)&.last
      json.image_file_url image_file_url(image, size)
    end
  end
end

if image.sled_image
  json.sled_image_id image.sled_image.id
end

if extend_response_with('attribution')
  json.attribution do
    if image.attribution
      json.partial ('/attribution/attributes'), attribution: image.attribution
    else
      json.not_provided true
    end
  end
end
