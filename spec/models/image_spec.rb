require 'rails_helper'

describe Image, type: :model, group: [:images] do

  let(:i) { FactoryBot.build(:valid_image) }

  # TODO: Update when Paperclip or Rspec gets modified, or transaction integration gets resolved
  # This causes the necessary callback to get fired within an rspec test, clearing the images.
  # Any destroy method will have to use the same.
  after(:each) { i.destroy }

  specify '#filename_depicts_object' do
    co = FactoryBot.create(:valid_collection_object)
    id = Identifier::Local::CatalogNumber.create!(
      namespace: FactoryBot.create(:valid_namespace),
      identifier: '123',
      identifier_object: co
    )

    i = Image.create!(
      image_file: Rack::Test::UploadedFile.new(Spec::Support::Utilities::Files.generate_tiny_random_sized_png(
        file_name: "#{id.cached}.png",
      ), 'image/png'),
      filename_depicts_object: true
    )

    expect(i.depictions.count).to eq(1)
    expect(co.depictions.count).to eq(1)
  end


  specify '#filename_depicts_object, not found error' do
    co = FactoryBot.create(:valid_collection_object)
    id = Identifier::Local::CatalogNumber.create!(
      namespace: FactoryBot.create(:valid_namespace),
      identifier: '123',
      identifier_object: co
    )

    i = Image.create(
      image_file: Rack::Test::UploadedFile.new(Spec::Support::Utilities::Files.generate_tiny_random_sized_png(
        file_name: 'unmatched.png',
      ), 'image/png'),
      filename_depicts_object: true
    )

    expect(i.errors.key?(:base)).to be_truthy
  end

  specify 'resaving image retains metadata' do
    a = FactoryBot.create(:valid_image)
    b = a.user_file_name
    c = a.width
    d = a.height

    a.save!
    expect(a.user_file_name).to eq(b)
    expect(a.height).to eq(c)
    expect(a.width).to eq(d)
  end

  specify 'replacing image updates metadata' do
    a = FactoryBot.create(
      :valid_image,
      image_file: Rack::Test::UploadedFile.new(Spec::Support::Utilities::Files.generate_tiny_random_sized_png(
        file_name: 'foo.png',
      ), 'image/png')
    )

    a.update!(
      image_file: Rack::Test::UploadedFile.new(Spec::Support::Utilities::Files.generate_tiny_random_sized_png(
        file_name: 'bar.png',
        x: 18,
        y: 18
      ), 'image/png')
    )

    expect(a.user_file_name).to eq('bar.png')
    expect(a.height).to eq(18)
    expect(a.width).to eq(18)
  end

  specify 'duplicate images are not allowed 1' do
    a = FactoryBot.create(:valid_image)
    expect(Image.new(image_file: a.image_file.blob).valid?).to be_falsey
  end

  specify 'duplicate images add image_file error' do
    a = FactoryBot.create(:valid_image)
    i = Image.new(image_file: a.image_file.blob)
    i.valid?
    expect(i.errors.include?(:image_file)).to be_truthy
  end

  specify 'duplicate images in a different project are allowed' do
    a = FactoryBot.create(:valid_image)
    i = Image.new(image_file: a.image_file.blob, project_id: FactoryBot.create(:valid_project).id)
    expect(i.valid?).to be_truthy
  end

  specify 'resaving an image is not a duplicate of itself' do
    a = FactoryBot.create(:valid_image)
    expect(a.valid?).to be_truthy
  end

  specify 'an existing duplicate does not block saving other changes' do
    a = FactoryBot.create(:valid_image)
    b = FactoryBot.create(:valid_image, project_id: FactoryBot.create(:valid_project).id)
    b.update_columns(project_id: a.project_id) # e.g. project unification before the images are merged
    expect(b.reload.update(pixels_to_centimeter: 10)).to be_truthy
  end

  specify '#deduplicate_create' do
    a = FactoryBot.create(:valid_image)
    expect(Image.deduplicate_create(image_file: a.image_file.blob)).to eq(a)
  end

  specify '#deduplicate_create, new image' do
    expect(Image.deduplicate_create(image_file: i.image_file.blob).new_record?).to be_truthy
  end

  context 'attachment validation' do
    specify 'image_file is required' do
      image = Image.new
      image.valid?
      expect(image.errors.include?(:image_file)).to be_truthy
    end

    specify 'image_file must be an image' do
      image = Image.new(image_file: Rack::Test::UploadedFile.new(Spec::Support::Utilities::Files.generate_pdf, 'application/pdf'))
      image.valid?
      expect(image.errors[:image_file]).to include('must be an image')
    end
  end

  context 'dimensions validation' do
    it 'rejects tiny images' do
      image = FactoryBot.build(:very_tiny_image)
      image.save
      expect(image.errors[:image_file]).to contain_exactly('height must be at least 16 pixels', 'width must be at least 16 pixels')
    end

    it 'accepts larger images' do
      expect(i).to be_valid
    end
  end

  context 'sha' do
    let(:sha) { '00ec7e524efd83ab3533c47bcb659bf6' } # md5sum spec/files/images/tiny.png

    specify '#sha is the hex MD5 of the original' do
      expect(i.sha).to eq(sha)
    end

    specify '#sha matches the Active Storage checksum' do
      expect(Image.sha_to_checksum(i.sha)).to eq(i.image_file.checksum)
    end

    specify '.checksum_to_sha is the inverse of .sha_to_checksum' do
      expect(Image.checksum_to_sha(Image.sha_to_checksum(sha))).to eq(sha)
    end

    specify 'image_file_fingerprint is populated from the checksum' do
      i.save!
      expect(i.image_file_fingerprint).to eq(sha)
    end

    specify '.with_sha finds the image' do
      i.save!
      expect(Image.with_sha(sha)).to contain_exactly(i)
    end

    specify '.with_sha is case insensitive' do
      i.save!
      expect(Image.with_sha(sha.upcase)).to contain_exactly(i)
    end

    specify '.with_sha does not match other images' do
      i.save!
      FactoryBot.create(:tiny_random_image)
      expect(Image.with_sha(sha).count).to eq(1)
    end

    specify '.with_sha returns none for a malformed sha' do
      i.save!
      expect(Image.with_sha('not/a+sha==')).to eq([])
    end
  end

  context 'pixels_to_centimeter validation' do
    it 'accepts nil' do
      i.pixels_to_centimeter = nil
      expect(i).to be_valid
    end

    it 'accepts a positive value' do
      i.pixels_to_centimeter = 118.5
      expect(i).to be_valid
    end

    it 'rejects zero' do
      i.pixels_to_centimeter = 0
      i.valid?
      expect(i.errors[:pixels_to_centimeter]).to be_present
    end

    it 'rejects a negative value' do
      i.pixels_to_centimeter = -5
      i.valid?
      expect(i.errors[:pixels_to_centimeter]).to be_present
    end

    it 'rejects a non numeric value' do
      i.pixels_to_centimeter = 'abc'
      i.valid?
      expect(i.errors[:pixels_to_centimeter]).to be_present
    end
  end

  specify 'it has no soft validation warning on duplicate image when image is unique' do
    i.save!
    i.soft_validate
    expect(i.soft_validations.messages_on(:image_file_fingerprint)).to eq([])
  end

  context 'with mulitiple images' do
    let!(:k) {FactoryBot.create(:valid_image)}

    before {
      i.save!
      i.soft_validate
      k.soft_validate
    }

    after { k.destroy }

    # TODO: Deprecated, remove when data are clean
    xspecify '#has_duplicate?' do
      expect(i.has_duplicate?).to be_truthy
      expect(k.has_duplicate?).to be_truthy
    end

    # TODO: Deprecated remove when data are clean
    xspecify '#duplicate_images' do
      expect(i.duplicate_images).to eq([k])
    end
  end

  specify 'TW attributes should be set before save' do
    weird = FactoryBot.build(:weird_image)
    expect(i.save).to be_truthy
    expect(weird.save).to be_truthy

    # 'valid images have an unmodified user_file_name' do
    expect(i.user_file_name).to eq('tiny.png')
    expect(weird.user_file_name).to eq('W3$rd fi(le%=name!.png')

    #check height & width
    expect(i.height).to eq(18)
    expect(i.width).to eq(18)
    expect(weird.height).to eq(68)
    expect(weird.width).to eq(400)

    weird.destroy!
  end

  context '.cropped' do
    before { i.save! }

    specify 'returns a cropped image with valid params' do
      result = Image.cropped({ id: i.id, x: '0', y: '0', width: '8', height: '8' })
      expect(result.columns).to eq(8)
      expect(result.rows).to eq(8)
    end

    specify 'returns a 1x1 image when height is negative' do
      result = Image.cropped({ id: i.id, x: '0', y: '0', width: '8', height: '-1' })
      expect(result.columns).to eq(1)
      expect(result.rows).to eq(1)
    end

    specify 'returns a 1x1 image when x is negative' do
      result = Image.cropped({ id: i.id, x: '-1', y: '0', width: '8', height: '8' })
      expect(result.columns).to eq(1)
      expect(result.rows).to eq(1)
    end
  end

  context 'storage' do
    specify 'creating an image stores the original' do
      i.save!
      expect(i.image_file.blob.service.exist?(i.image_file.key)).to be_truthy
    end

    specify 'destroying an image purges the original' do
      i.save!
      expect { i.destroy! }.to have_enqueued_job(ActiveStorage::PurgeJob)
    end

    specify '#with_original_file_path yields a readable path to the original' do
      i.save!
      expect(i.with_original_file_path { |path| File.binread(path) }).to eq(File.binread(Rails.root + 'spec/files/images/tiny.png'))
    end
  end

  context 'variants' do
    before { i.save! }

    specify 'thumb fits in DEFAULT_SIZES[:thumb] and is a png' do
      v = i.image_file.variant(:thumb).processed
      img = Vips::Image.new_from_buffer(v.download, '')
      expect(img.width).to be <= Image::DEFAULT_SIZES[:thumb][:width]
      expect(img.height).to be <= Image::DEFAULT_SIZES[:thumb][:height]
      expect(Marcel::MimeType.for(StringIO.new(v.download))).to eq('image/png')
    end

    specify 'medium is a jpeg' do
      v = i.image_file.variant(:medium).processed
      expect(Marcel::MimeType.for(StringIO.new(v.download))).to eq('image/jpeg')
    end

    specify '#variant_dimensions matches the generated variants' do
      weird = FactoryBot.create(:weird_image) # 400x68
      [:thumb, :medium].each do |size|
        img = Vips::Image.new_from_buffer(weird.image_file.variant(size).processed.download, '')
        expect(weird.variant_dimensions(size)).to eq([img.width, img.height])
      end
      weird.destroy!
    end

    specify '#variant_dimensions does not upscale' do
      expect(i.variant_dimensions(:medium)).to eq([18, 18])
    end

    specify 'variants are not upscaled' do
      v = i.image_file.variant(:medium).processed
      img = Vips::Image.new_from_buffer(v.download, '')
      expect([img.width, img.height]).to eq([18, 18])
    end

    context 'EXIF rotated original' do
      # Stored 40x20, displayed (and variants generated) 20x40
      let(:rotated) {
        Image.create!(image_file: Rack::Test::UploadedFile.new(
          Spec::Support::Utilities::Files.generate_vips_image(file_name: 'rotated.jpg', x: 40, y: 20, orientation: 6), 'image/jpeg'
        ))
      }

      after { rotated.destroy! }

      specify 'width and height are the stored pixel dimensions' do
        expect([rotated.width, rotated.height]).to eq([40, 20])
      end

      specify 'blob metadata has the displayed dimensions' do
        expect(rotated.image_file.metadata.values_at('width', 'height')).to eq([20, 40])
      end

      specify '#variant_dimensions matches the generated (auto-oriented) variants' do
        [:thumb, :medium].each do |size|
          img = Vips::Image.new_from_buffer(rotated.image_file.variant(size).processed.download, '')
          expect(rotated.variant_dimensions(size)).to eq([img.width, img.height])
        end
      end
    end

    # HEVC codecs are often not packaged (patents), e.g. Fedora needs RPM Fusion's libheif-freeworld
    context 'HEIC' do
      before do
        Vips::Image.black(16, 16).heifsave_buffer(compression: :hevc)
      rescue Vips::Error
        skip 'libheif has no HEVC encoder'
      end

      before do
        @heic = Image.create!(image_file: Rack::Test::UploadedFile.new(
          Spec::Support::Utilities::Files.generate_vips_image(file_name: 'rotated.heic', x: 40, y: 20, orientation: 6), 'image/heic'
        ))
      end

      after { @heic&.destroy! }

      # libheif applies HEIF's (container) rotation on read, unlike JPEG's EXIF Orientation
      specify 'width and height are as displayed' do
        expect([@heic.width, @heic.height]).to eq([20, 40])
      end

      specify 'variants can be generated and match #variant_dimensions' do
        [:thumb, :medium].each do |size|
          img = Vips::Image.new_from_buffer(@heic.image_file.variant(size).processed.download, '')
          expect(@heic.variant_dimensions(size)).to eq([img.width, img.height])
        end
      end

      # 10 bit HEIC has the heix brand, see config/initializers/vendor/marcel.rb
      specify 'a 10 bit HEIC is an image' do
        path = File.join(Rails.configuration.x.test_tmp_file_dir, 'ten_bit.heic')
        (Vips::Image.black(20, 20, bands: 3) + 30000).cast(:ushort).copy(interpretation: :rgb16).heifsave(path, bitdepth: 10)
        image = Image.create!(image_file: Rack::Test::UploadedFile.new(path, 'image/heic'))
        expect(image.image_file.content_type).to eq('image/heic')
        image.destroy!
      end
    end

    # Brands after QuickTime's generic ftyp in Marcel's table, see config/initializers/vendor/marcel.rb
    { 'heix' => 'image/heic', 'mif1' => 'image/heif', 'heic' => 'image/heic' }.each do |brand, content_type|
      specify "an ftyp #{brand} file is identified as #{content_type}" do
        header = "\x00\x00\x00\x18ftyp#{brand}\x00\x00\x00\x00mif1#{brand}".b
        expect(Marcel::MimeType.for(StringIO.new(header))).to eq(content_type)
      end
    end

    context 'SVG' do
      let(:svg_path) {
        path = File.join(Rails.configuration.x.test_tmp_file_dir, 'i.svg')
        File.write(path, '<svg xmlns="http://www.w3.org/2000/svg" width="400" height="200"><rect width="400" height="200" fill="teal"/></svg>')
        path
      }

      # librsvg, rather than ImageMagick (which may hand off to e.g. Inkscape)
      specify 'is read by the libvips svg loader' do
        expect(Vips::Image.new_from_file(svg_path).get('vips-loader')).to eq('svgload')
      end

      specify 'images can be created and have (raster) variants' do
        image = Image.create!(image_file: Rack::Test::UploadedFile.new(svg_path, 'image/svg+xml'))
        expect([image.width, image.height]).to eq([400, 200])
        { thumb: 'image/png', medium: 'image/jpeg' }.each do |size, content_type|
          bytes = image.image_file.variant(size).processed.download
          img = Vips::Image.new_from_buffer(bytes, '')
          expect(Marcel::MimeType.for(StringIO.new(bytes))).to eq(content_type)
          expect([img.width, img.height]).to eq(image.variant_dimensions(size))
        end
        image.destroy!
      end
    end

    # Loaders Active Storage blocks by default, see config/initializers/vendor/vips.rb
    {
      'image/jp2' => -> { Spec::Support::Utilities::Files.generate_vips_image(file_name: 'i.jp2') },
      'image/bmp' => -> { # libvips can't save BMP
        path = File.join(Rails.configuration.x.test_tmp_file_dir, 'i.bmp')
        Magick::Image.new(40, 20).write(path)
        path
      }
    }.each do |content_type, generate|
      specify "#{content_type} images can be created and have variants" do
        image = Image.create!(image_file: Rack::Test::UploadedFile.new(generate.call, content_type))
        expect([image.width, image.height]).to eq([40, 20])
        v = image.image_file.variant(:thumb).processed
        expect(Marcel::MimeType.for(StringIO.new(v.download))).to eq('image/png')
        image.destroy!
      end
    end
  end

  specify 'is the missing image jpg path set & present' do
    # TODO we'll need to test that this actually works like we think it does.
    # I believe that paperclip just looks for that path as stated in the const.
    expect(File.exist?(Rails.root.to_s + Image::MISSING_IMAGE_PATH)).to be_truthy
  end

  context 'concerns' do
    it_behaves_like 'identifiable'
    it_behaves_like 'notable'
    it_behaves_like 'taggable'
    it_behaves_like 'is_data'
  end

end
