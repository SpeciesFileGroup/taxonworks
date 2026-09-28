# Marcel (Active Storage content type identification) re-adds image/heic ahead of its other rules
# with only the `heic` brand. The `heix` brand (10 bit HEIC, e.g. HDR phone photos) falls through to
# QuickTime's generic `ftyp` rule and is identified as video/quicktime, i.e. not an image.
Marcel::MimeType.extend 'image/heic', magic: [[4, 'ftypheic'], [4, 'ftypheix']], extensions: %w{heic}
