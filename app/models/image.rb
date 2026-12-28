# An Image is just that, as it is stored in the filesystem. No additional metadata beyond file descriptors is included here.
# More broadly we consider an Image to be the digital encoding of a radiation-derived observation. This lets Images
# conceptually include things like 3D volumetric models, ASCII drawings, or other data that were generated from (originated based on)
# light (radiation) interacting with life.
#
# The file is stored with Active Storage (`image_file`); variants are generated lazily with libvips.
# ImageMagick (rmagick) is still used for cropping/scaling.
#
# @!attribute user_file_name
#   @return [String]
#   The name of the file as uploaded by the user.
#
# @!attribute height
#   @return [Integer]
#     the height of the source image in px, as stored (EXIF orientation not applied), see #displayed_dimensions
#
# @!attribute width
#   @return [Integer]
#     the width of the source image in px, as stored (EXIF orientation not applied), see #displayed_dimensions
#
# @!attribute image_file_fingerprint
#   @return [String]
#   Hex MD5 of the image file (see #sha). Transitional, the Active Storage blob checksum is the source of truth.
#
# @!attribute image_file_file_name
#   @return [String]
#   Legacy Paperclip, no longer written.
#
# @!attribute image_file_content_type
#   @return [String]
#   Legacy Paperclip, no longer written.
#
# @!attribute image_file_file_size
#   @return [Integer]
#   Legacy Paperclip, no longer written.
#
# @!attribute image_file_updated_at
#   @return [Integer]
#   Legacy Paperclip, no longer written.
#
# @!attribute image_file_meta
#   @return (String)
#   Legacy paperclip_meta, no longer written.
#
# @!attribute pixels_to_centimeter
#   @return [Float, nil]
#      used to generate scale bars on the fly
#
class Image < ApplicationRecord
  include Housekeeping
  include Shared::Identifiers
  include Shared::Notes
  include Shared::Tags
  include Shared::ProtocolRelationships
  include Shared::Citations
  include Shared::Attributions
  include Image::DwcMediaExtensions
  include Shared::IsData
  include SoftValidation

  include Image::Sled

  # ANY non-blank? value here will attempt to also create a depiction
  # for the Image, linking it to a CollectionObject
  attr_accessor :filename_depicts_object

  MISSING_IMAGE_PATH = '/public/images/missing.jpg'.freeze

  GRAPH_ENTRY_POINTS = [:depictions]

  DEFAULT_SIZES = {
    thumb: { width: 100, height: 100 },
    medium: { width: 300, height: 300 }
  }.freeze

  has_one :sled_image, dependent: :destroy, inverse_of: :image

  has_many :depictions, inverse_of: :image, dependent: :restrict_with_error

  has_many :collection_objects, through: :depictions, source: :depiction_object, source_type: 'CollectionObject'
  has_many :otus, through: :depictions, source: :depiction_object, source_type: 'Otu'

  before_validation :extract_tw_attributes, if: :image_file_changed?
  after_validation :stub_depiction, if: Proc.new {|n| !n.filename_depicts_object.blank?}

  # Variants are generated lazily, on first request. libvips auto-orients from EXIF.
  has_one_attached :image_file do |attachable|
    attachable.variant :thumb,
      resize_to_limit: [DEFAULT_SIZES[:thumb][:width], DEFAULT_SIZES[:thumb][:height]],
      format: :png,
      saver: { strip: true }
    attachable.variant :medium,
      resize_to_limit: [DEFAULT_SIZES[:medium][:width], DEFAULT_SIZES[:medium][:height]],
      format: :jpg,
      saver: { strip: true }
  end

  validate :image_file_attached_image
  validate :image_dimensions_too_short, if: :image_file_changed?
  validate :image_file_unique_in_project, if: :image_file_changed?
  validates :pixels_to_centimeter, numericality: { greater_than: 0 }, allow_nil: true

  # @param sha [String] hex MD5 of an image file
  scope :with_sha, -> (sha) {
    if sha.to_s.match?(/\A\h{32}\z/)
      joins(image_file_attachment: :blob).where(active_storage_blobs: { checksum: sha_to_checksum(sha) })
    else
      none
    end
  }

  accepts_nested_attributes_for :sled_image, allow_destroy: true

  accepts_nested_attributes_for :depictions, allow_destroy: false

  scope :with_taxon_names, -> {
    joins(:depictions)
    .joins("JOIN otus ON depictions.depiction_object_type = 'Otu' AND depictions.depiction_object_id = otus.id")
    .joins("JOIN taxon_names ON taxon_names.id = otus.taxon_name_id")
  }

  # This is bad and you should feel bad if your digitization workflow uses it.
  def stub_depiction
    identifier = File.basename(user_file_name.to_s, '.*')

    co = CollectionObject.joins(:identifiers).where(
      identifiers: {cached: identifier},
      project_id: Current.project_id,
    ).first

    if co.nil?
      errors.add(:base, 'filename does not match any known CollectionObject identifier')
      return
    end

    depictions.build(
      depiction_object_id: co.id,
      depiction_object_type: 'CollectionObject',
      by: Current.user_id,
      project_id: Current.project_id
    )
  end

  # Replaces Image.create!
  def self.deduplicate_create(image_params)
    image = Image.new(image_params)

    if image.image_file.attached? && i = Image.where(project_id: Current.project_id).with_sha(image.sha).first
      return i
    else
      return image
    end
  end

  # @param sha [String] hex MD5
  # @return [String] the equivalent Active Storage checksum (base64 MD5)
  def self.sha_to_checksum(sha)
    Base64.strict_encode64([sha].pack('H*'))
  end

  # @param checksum [String] Active Storage checksum (base64 MD5)
  # @return [String] the equivalent hex MD5
  def self.checksum_to_sha(checksum)
    Base64.decode64(checksum).unpack1('H*')
  end

  # EXIF Orientation 5-8 turns the image a quarter turn for display.
  # @param vips_image [Vips::Image]
  # @return [Array] [width, height] as displayed (and as variants are generated)
  def self.dimensions_as_displayed(vips_image)
    orientation = vips_image.get_typeof('orientation') == 0 ? 1 : vips_image.get('orientation')
    if [5, 6, 7, 8].include?(orientation)
      [vips_image.height, vips_image.width]
    else
      [vips_image.width, vips_image.height]
    end
  end

  # @return [String, nil] hex MD5 of the original image file
  def sha
    return nil if !image_file.attached?
    self.class.checksum_to_sha(image_file.checksum)
  end

  # @return [Array] [width, height] after EXIF orientation, from the blob metadata;
  #   falls back to (stored) width and height
  def displayed_dimensions
    w, h = image_file.attached? ? image_file.metadata.values_at(:width, :height) : nil
    w && h ? [w, h] : [width, height]
  end

  # Variants are generated lazily, so their dimensions are computed rather than read.
  # Mirrors resize_to_limit on the auto-oriented image: keep aspect ratio, fit within the box, never upscale.
  # @param size [Symbol] a key of DEFAULT_SIZES
  # @return [Array, nil] [width, height]
  def variant_dimensions(size)
    w, h = displayed_dimensions
    return nil if w.nil? || h.nil?
    box = DEFAULT_SIZES[size.to_sym]
    scale = [1.0, box[:width].to_f / w, box[:height].to_f / h].min
    [(w * scale).round, (h * scale).round]
  end

  # @return [Boolean] true if the original file is attached and present in storage
  def image_file_available?
    image_file.attached? && image_file.blob.service.exist?(image_file.key)
  end

  # Yields a local filesystem path to the original image file.
  # On Disk storage this is the stored file itself, otherwise a downloaded tempfile.
  # @return the value of the block
  def with_original_file_path
    blob = image_file.blob
    if blob.service.respond_to?(:path_for)
      yield blob.service.path_for(blob.key)
    else
      blob.open { |file| yield file.path }
    end
  end

  def sqed_depiction
    depictions.joins(:sqed_depiction).first&.sqed_depiction
  end

  # TODO:
  # Deprecated, once images are de-duplicated
  #   this will be removed
  # @return [Boolean]
  def has_duplicate?
    Image.with_sha(sha).count > 1
  end

  # TODO:
  # Deprecated, once images are de-duplicated
  #   this will be removed. No duplicate images can now be created
  # @return [Array]
  def duplicate_images
    Image.with_sha(sha).where.not(id:).to_a
  end

  # @return [Hash]
  # returns a hash of EXIF data if present, empty hash if not.do
  # EXIF data tags/specifications -  http://web.archive.org/web/20131018091152/http://exif.org/Exif2-2.PDF
  def exif
    ret_val = {} # return value

    unless self.new_record? # only process if record exists
      tmp, _status = with_original_file_path { |path| Open3.capture2('identify', '-format', "%[EXIF:*]\n", path) } # returns a string (exif:tag=value\n)
      # following removes the exif, spits and recombines string as a hash
      ret_val = tmp.split("\n").collect { |b| b.gsub('exif:', '').split('=') }
        .inject({}) { |hsh, c| hsh.merge(c[0] => c[1]) }
      # might be able to tmp.split("\n").collect { |b|
      # b.gsub("exif:", "").split("=")
      # }.inject(ret_val) { |hsh, c|
      #   hsh.merge(c[0] => c[1])
      # }
    end

    ret_val # return
  end

  # TODO: move to /lib
  # @return [Nil]
  #  currently handling this client side
  def gps_data
    # if there is EXIF data, pulls out geographic coordinates & returns hash of lat/long in decimal degrees
    # (5 digits after decimal point if available)
    # EXIF gps information is in http://web.archive.org/web/20131018091152/http://exif.org/Exif2-2.PDF section 4.6.6
    # note that cameras follow specifications, but EXIF data can be edited manually and may not follow specifications.

    # check if gps data is in d m s (could be edited manually)
    #   => format dd/1,mm/1,ss/1 or dd/1,mmmm/100,0/1 or 40/1, 5/1, 314437/10000
    # N = +
    # S = -
    # E = +
    # W = -
    # Altitude should be based on reference of sea level
    # GPSAltitudeRef is 0 for above sea level, and 1 for below sea level

    # From discussion with Jim -
    # create a utility library called "GeoConvert" and define single method
    # that will convert from degrees min sec to decimal degree
    # - maybe 2 versions? - one returns string, other decimal?
  end

  # Returns the true, unscaled height/width ratio
  # @return [Float]
  def hw_ratio
    raise if height.nil? || width.nil? # if they are something has gone badly wrong
    return (height.to_f / width.to_f)
  end

  # rubocop:disable Style/StringHashKeys
  # used in ImageHelper#image_thumb_tag
  # asthetic scaling of very narrow images in thumbnails
  # @return [Hash]
  def thumb_scaler
    a = self.hw_ratio
    if a < 0.6
      { 'width' => 200, 'height' => 200 * a}
    else
      {}
    end
  end
  # rubocop:enable Style/StringHashKeys

  # the scale factor is typically the same except in a few cases where we skew small thumbs
  # @param [Symbol] size
  # @return [Float]
  def width_scale_for_size(size = :medium)
    (width_for_size(size).to_f / width.to_f)
  end

  # @param [Symbol] size
  # @return [Float]
  def height_scale_for_size(size = :medium)
    height_for_size(size).to_f / height.to_f
  end

  # @param [Symbol] size
  # @return [Float]
  def width_for_size(size = :medium)
    a = self.hw_ratio
    case size
    when :thumb
      a < 0.6 ? 200.0 : ((width.to_f / height.to_f ) * 160.0)
    when :medium
      a < 1 ? 640.0 : 640.0 / a
    when :big
      a < 1 ? 1600.0 : 1600.0 / a
    when :original
      width
    else
      nil
    end
  end

  # @param [Symbol] size
  # @return [Float]
  def height_for_size(size = :medium)
    a = self.hw_ratio
    case size
    when :thumb
      a < 0.6 ? 213.0 * height.to_f / width.to_f : 160
    when :medium
      a < 1 ? a * 640 : 640
    when :big
      a < 1 ? a * 1600 : 1600
    when :original
      height
    else
      nil
    end
  end

  #  def filename(layout_section_type)
  #    'tmp/' + tempfile(layout_section_type).path.split('/').last
  #  end

  #  def tempfile(layout_section_type)
  #    tempfile = Tempfile.new([layout_section_type.to_s, '.jpg'], "#{Rails.root.to_s}/public/images/tmp", encoding: 'ASCII-8BIT' )
  #    tempfile.write(zoomed_image(layout_section_type).to_blob)
  #    tempfile
  #  end

  # @param [ActionController::Parameters] params
  # @return [Magick::Image]
  def self.cropped(params)
    image = Image.find(params[:id])
    img = image.with_original_file_path { |path| Magick::Image.read(path).first }
    x = params[:x].to_i
    y = params[:y].to_i
    w = params[:width].to_i
    h = params[:height].to_i
    begin
      raise ArgumentError, "invalid crop parameters: x=#{x}, y=#{y}, width=#{w}, height=#{h}" if w <= 0 || h <= 0 || x < 0 || y < 0
      # img.crop(x, y, width, height, true)
      cropped = img.crop(x, y, w, h, true)
    rescue ArgumentError, RuntimeError, Magick::ImageMagickError
      cropped = img.crop(0,0, 1, 1)  # return a single pixel on error ! TODO: make/return an error image
    ensure
      img.destroy!
    end
    cropped
  end

  # @param [ActionController::Parameters] params
  # @return [Magick::Image]
  def self.resized(params)
    c = cropped(params)
    resized = c.resize(params[:new_width].to_i, params[:new_height].to_i) #.sharpen(0x1)
    c.destroy!
    resized
  end

  # @param [ActionController::Parameters] params
  # @return [Magick::Image, nil]
  def self.scaled_to_box(params)
    return nil if params[:box_width].to_f == 0 || params[:box_height].to_f == 0
    begin
      c = cropped(params)
      ratio = c.columns.to_f / c.rows.to_f
      box_ratio = params[:box_width].to_f / params[:box_height].to_f
      # TODO: special considerations for 1:1?

      if box_ratio > 1
        if ratio > 1 # wide into wide
          scaled = c.resize(
            params[:box_width].to_i,
            (params[:box_height].to_f / ratio * box_ratio).to_i
          ) #.sharpen(0x1)
        else # tall into wide
          scaled = c.resize(
            (params[:box_width ].to_f * ratio / box_ratio).to_i,
            params[:box_height].to_i
          ) #.sharpen(0x1)
        end
      else # <
        if ratio > 1 # wide into tall
          scaled = c.resize(
            params[:box_width].to_i,
            (params[:box_height].to_f / ratio * box_ratio).to_i
          ) #.sharpen(0x1)
        else # tall into tall # TODO: or 1:1?!
          scaled = c.resize(
            (params[:box_width].to_f * ratio / box_ratio ).to_i,
            (params[:box_height].to_f ).to_i
          ) #.sharpen(0x1)
        end
      end
      c.destroy!
    rescue Magick::ImageMagickError
      nil
    end
    scaled
  end

  # @param [ActionController::Parameters] params
  # @return [String]
  def self.scaled_to_box_blob(params)
    self.to_blob!(scaled_to_box(params))
  end

  # @param [ActionController::Parameters] params
  # @return [String]
  def self.resized_blob(params)
    self.to_blob!(resized(params))
  end

  # @param [ActionController::Parameters] params
  # @return [String]
  def self.cropped_blob(params)
    self.to_blob!(cropped(params))
  end

  def original_as_png
    img = with_original_file_path { |path| Magick::Image.read(path).first }
    self.class.to_blob!(img, 'png')
  end

  # @param used_on [String] required, a depictable base class name like  `Otu`, `Content`, or `CollectionObject`
  # @return [Scope]
  #   the max 10 most recently used images, as `used_on`
  def self.used_recently(user_id, project_id, used_on = '')
    i = arel_table
    d = Depiction.arel_table

    # i is a select manager
    j = d.project(d['image_id'], d['updated_at'], d['depiction_object_type']).from(d)
      .where(d['updated_at'].gt( 1.week.ago ))
      .where(d['updated_by_id'].eq(user_id))
      .where(d['project_id'].eq(project_id))
      .order(d['updated_at'].desc)

    z = j.as('recent_i')

    k = Arel::Nodes::InnerJoin.new(z, Arel::Nodes::On.new(
      z['image_id'].eq(i['id']).and(z['depiction_object_type'].eq(used_on))
    ))

    joins(k).distinct.pluck(:id)
  end

  # @param target [String] required, one of nil, `AssertedDistribution`, `Content`, `BiologicalAssociation`, 'TaxonDetermination'
  # @return [Hash] images optimized for user selection
  def self.select_optimized(user_id, project_id, target = nil)
    r = used_recently(user_id, project_id, target)
    h = {
      quick: [],
      pinboard: Image.pinned_by(user_id).where(project_id:).pinboard_ordered.to_a,
      recent: []
    }

    if target && !r.empty?
      h[:recent] = (
        Image.where('"images"."id" IN (?)', r.first(5) ).to_a +
        Image.where(project_id:, created_by_id: user_id, created_at: 3.hours.ago..Time.now)
        .order('updated_at DESC')
        .limit(3).to_a
      ).uniq.sort{|a,b| a.updated_at <=> b.updated_at}

      h[:quick] = (
        Image.pinned_by(user_id).pinboard_inserted.where(project_id:).to_a +
        Image.where('"images"."id" IN (?)', r.first(4) ).to_a)
        .uniq.sort{|a,b| a.updated_at <=> b.updated_at}
    else
      h[:recent] = Image.where(project_id:).order('updated_at DESC').limit(10).to_a
      h[:quick] = Image.pinned_by(user_id).pinboard_inserted.where(pinboard_items: {project_id:}).order('updated_at DESC')
    end

    h
  end

  protected

  # Runs before validation (the file is not uploaded to storage until after commit),
  # so dimensions are read from the pending attachable.
  def extract_tw_attributes
    self.user_file_name = pending_image_file_original_filename
    header = pending_image_file_header
    self.width, self.height = header ? [header.width, header.height] : [nil, nil]
    record_displayed_dimensions(header) if header
    self.image_file_fingerprint = sha
  end

  # @return [Boolean] true if a new file is being attached
  def image_file_changed?
    attachment_changes['image_file'].is_a?(ActiveStorage::Attached::Changes::CreateOne)
  end

  private

  # Converts image to blob and releases memory of img (image cannot be used afterwards)
  # @param [Magick::Image] img
  # @return [String] a JPG representation of the image
  #   !! Always converts to .jpg, this may need abstraction later
  #   Returns an empty string if no image
  def self.to_blob!(img, format = 'jpg')
    return '' if img.nil?
    img.format = format
    blob = img.to_blob
    img.destroy!
    blob
  end

  def image_file_attached_image
    if !image_file.attached?
      errors.add(:image_file, :blank)
    elsif !image_file.content_type.to_s.start_with?('image/')
      errors.add(:image_file, 'must be an image')
    end
  end

  def image_dimensions_too_short
    return if !image_file.attached?

    if width.nil? || height.nil?
      errors.add(:image_file, 'unable to extract image dimensions')
      return
    end

    errors.add(:image_file, 'width must be at least 16 pixels') if width < 16
    errors.add(:image_file, 'height must be at least 16 pixels') if height < 16
  end

  def image_file_unique_in_project
    return if !image_file.attached?

    duplicates = Image.where(project_id:).with_sha(sha)
    duplicates = duplicates.where.not(id:) if persisted?
    errors.add(:image_file, 'is a duplicate of an existing image in this project') if duplicates.exists?
  end

  def pending_image_file_original_filename
    attachable = attachment_changes['image_file'].attachable
    if attachable.respond_to?(:original_filename)
      attachable.original_filename
    else
      image_file.filename.to_s
    end
  end

  # What the Active Storage analyzer would record later, in a job; the header is already open here.
  # Only for a new blob, an existing one has already been analyzed.
  def record_displayed_dimensions(header)
    blob = image_file.blob
    return if blob.persisted?

    displayed_width, displayed_height = self.class.dimensions_as_displayed(header)
    blob.metadata = blob.metadata.merge(width: displayed_width, height: displayed_height, analyzed: true)
  end

  # Reads only the image header.
  # @return [Vips::Image, nil] nil if the file can't be read as an image
  def pending_image_file_header
    require 'vips'
    attachable = attachment_changes['image_file'].attachable

    if attachable.respond_to?(:path) && attachable.path
      Vips::Image.new_from_file(attachable.path.to_s)
    elsif attachable.is_a?(Hash)
      io = attachable[:io]
      buffer = io.read
      io.rewind
      Vips::Image.new_from_buffer(buffer, '')
    else # an existing, already uploaded, blob
      Vips::Image.new_from_buffer(image_file.blob.download, '')
    end
  rescue Vips::Error
    nil
  end

end
