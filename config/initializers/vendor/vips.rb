# Active Storage blocks libvips's unfuzzed ("untrusted") loaders. Re-enable those that
# Image formats in use depend on:
#   * Jp2k - JPEG 2000 (openjpeg)
#   * Svg - SVG (librsvg), which doesn't run SVG script; preferred over ImageMagick, which may
#     hand SVG off to e.g. Inkscape
#   * Magick - ImageMagick, for e.g. BMP, PSD, XCF
# These are the same decoders already applied to every Image original via RMagick
# (cropping, scaling, as_png), and previously by Paperclip; ImageMagick's policy.xml still applies.
#
# Loaded here so Active Storage's block is in place first, and can't be applied again after this.
require 'active_storage/vips'

if ActiveStorage::VIPS_AVAILABLE
  # ImageMagick 7 and 6 builds of libvips name the loader differently, unknown names are ignored
  %w{VipsForeignLoadJp2k VipsForeignLoadSvg VipsForeignLoadMagick7 VipsForeignLoadMagick}.each do |loader|
    Vips.block(loader, false)
  end
end
