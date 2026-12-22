# The order here is the order of slices in the radial annotator: clockwise from
# 3 o'clock, so the start of the list is at the lower right, the middle at the
# left, and the end at the upper right. Types an object doesn't support are skipped.
ANNOTATION_TYPES = [
  :tags,
  :citations,
  :conveyances,
  :alternate_values,
  :depictions,
  :confidences,
  :protocol_relationships,
  :documentation,
  :identifiers,
  :data_attributes,
  :notes,
  :attribution,
  :verifiers
].freeze
