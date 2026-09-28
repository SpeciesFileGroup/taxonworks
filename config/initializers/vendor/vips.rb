# Active Storage blocks libvips's unfuzzed ("untrusted") loaders. Re-enable the two that
# Image formats in use depend on:
#   * Jp2k - JPEG 2000 (openjpeg)
#   * Magick - ImageMagick, for e.g. BMP, PSD, SVG, XCF
# These are the same decoders already applied to every Image original via RMagick
# (cropping, scaling, as_png), and previously by Paperclip; ImageMagick's policy.xml still applies.
#
# Loaded here so Active Storage's block is in place first, and can't be applied again after this.
require 'active_storage/vips'

if ActiveStorage::VIPS_AVAILABLE
  # ImageMagick 7 and 6 builds of libvips name the loader differently, unknown names are ignored
  %w{VipsForeignLoadJp2k VipsForeignLoadMagick7 VipsForeignLoadMagick}.each do |loader|
    Vips.block(loader, false)
  end
end
