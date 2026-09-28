require 'rails_helper'

describe Export::Packagers::Images, type: :model do
  let(:project) { Project.find(1) }

  class FakeZip
    attr_reader :files

    def initialize
      @files = {}
    end

    def write_deflated_file(name)
      sink = StringIO.new
      yield sink
      @files[name] = sink.string
    end
  end

  def named_png(name)
    Rack::Test::UploadedFile.new(Spec::Support::Utilities::Files.generate_tiny_random_png(file_name: name), 'image/png')
  end

  specify 'streams image bytes into the zip' do
    image = FactoryBot.create(:valid_image)

    packager = described_class.new(
      query_params: { image_id: [image.id] },
      project_id: project.id
    )

    zip = FakeZip.new
    packager.stream(entries: packager.groups(max_bytes: 10.megabytes).first, zip_streamer: ->(&block) { block.call(zip) }, group_index: 0)

    expect(zip.files['tiny.png'].b).to eq(File.binread(Rails.root + 'spec/files/images/tiny.png'))
  end

  specify 'builds grouped preview data for selected images' do
    image_a = FactoryBot.create(:tiny_random_image)
    image_b = FactoryBot.create(:tiny_random_image)

    packager = described_class.new(
      query_params: { image_id: [image_a.id, image_b.id] },
      project_id: project.id
    )

    preview = packager.preview(max_bytes: 10.megabytes)

    expect(preview[:images].length).to eq(2)
    expect(preview[:groups].length).to eq(1)
    expect(preview[:images].map { |i| i[:id] }).to contain_exactly(image_a.id, image_b.id)
  end

  specify 'splits images into multiple groups when size exceeds max' do
    image_a = FactoryBot.create(:tiny_random_image)
    image_b = FactoryBot.create(:tiny_random_image)

    # Set sizes to force grouping
    image_a.image_file.blob.update_column(:byte_size, 2.megabytes)
    image_b.image_file.blob.update_column(:byte_size, 2.megabytes)

    packager = described_class.new(
      query_params: { image_id: [image_a.id, image_b.id] },
      project_id: project.id
    )

    preview = packager.preview(max_bytes: 1.5.megabytes)

    expect(preview[:groups].length).to eq(2)
  end

  specify 'includes image metadata in preview' do
    image = FactoryBot.create(:tiny_random_image)

    packager = described_class.new(
      query_params: { image_id: [image.id] },
      project_id: project.id
    )

    preview = packager.preview(max_bytes: 10.megabytes)

    image_data = preview[:images].first
    expect(image_data[:id]).to eq(image.id)
    expect(image_data[:name]).to eq(image.image_file.filename.to_s)
    expect(image_data[:size]).to eq(image.image_file.byte_size)
    expect(image_data[:width]).to eq(image.width)
    expect(image_data[:height]).to eq(image.height)
    expect(image_data[:group_index]).to eq(0)
    expect(image_data[:available]).to be(true)
  end

  specify 'returns empty preview when no image_ids provided' do
    packager = described_class.new(
      query_params: { image_id: [] },
      project_id: project.id
    )

    preview = packager.preview(max_bytes: 10.megabytes)

    expect(preview[:images]).to eq([])
    expect(preview[:groups]).to eq([])
    expect(preview[:images]).to eq([])
  end

  specify '#file_available? returns true when file exists' do
    image = FactoryBot.create(:tiny_random_image)

    packager = described_class.new(
      query_params: { image_id: [image.id] },
      project_id: project.id
    )

    expect(packager.file_available?(image)).to be(true)
  end

  specify '#groups returns grouped images' do
    image_a = FactoryBot.create(:tiny_random_image)
    image_b = FactoryBot.create(:tiny_random_image)

    image_a.image_file.blob.update_column(:byte_size, 2.megabytes)
    image_b.image_file.blob.update_column(:byte_size, 2.megabytes)

    packager = described_class.new(
      query_params: { image_id: [image_a.id, image_b.id] },
      project_id: project.id
    )

    groups = packager.groups(max_bytes: 1.5.megabytes)

    expect(groups.length).to eq(2)
    expect(groups.flatten.map(&:id)).to contain_exactly(image_a.id, image_b.id)
  end

  context 'with unavailable files' do
    specify 'group size only counts available files' do
      image_a = FactoryBot.create(:tiny_random_image)
      image_b = FactoryBot.create(:tiny_random_image)

      image_a.image_file.blob.update_column(:byte_size, 1.megabyte)
      image_b.image_file.blob.update_column(:byte_size, 2.megabytes)

      packager = described_class.new(
        query_params: { image_id: [image_a.id, image_b.id] },
        project_id: project.id
      )

      # Make second image unavailable by stubbing file existence
      allow(ActiveStorage::Blob.service).to receive(:exist?).and_call_original
      allow(ActiveStorage::Blob.service).to receive(:exist?).with(image_b.image_file.key).and_return(false)

      preview = packager.preview(max_bytes: 10.megabytes)

      # Both images should be in the group
      expect(preview[:groups].first[:image_ids].length).to eq(2)

      # But size should only count the available image (1 MB)
      expect(preview[:groups].first[:size]).to eq(1.megabyte)

      # available_count should be 1
      expect(preview[:groups].first[:available_count]).to eq(1)
    end

    specify 'marks images as unavailable in serialized data' do
      image = FactoryBot.create(:tiny_random_image)

      packager = described_class.new(
        query_params: { image_id: [image.id] },
        project_id: project.id
      )

      allow(ActiveStorage::Blob.service).to receive(:exist?).and_call_original
      allow(ActiveStorage::Blob.service).to receive(:exist?).with(image.image_file.key).and_return(false)

      preview = packager.preview(max_bytes: 10.megabytes)

      image_data = preview[:images].first
      expect(image_data[:available]).to be(false)
    end

    specify 'unavailable files do not cause premature group splits' do
      image_a = FactoryBot.create(:tiny_random_image)
      image_b = FactoryBot.create(:tiny_random_image)
      image_c = FactoryBot.create(:tiny_random_image)

      image_a.image_file.blob.update_column(:byte_size, 1.megabyte)
      image_b.image_file.blob.update_column(:byte_size, 1.megabyte)
      image_c.image_file.blob.update_column(:byte_size, 1.megabyte)

      packager = described_class.new(
        query_params: { image_id: [image_a.id, image_b.id, image_c.id] },
        project_id: project.id
      )

      # Make first two images unavailable
      allow(ActiveStorage::Blob.service).to receive(:exist?).and_call_original
      allow(ActiveStorage::Blob.service).to receive(:exist?).with(image_a.image_file.key).and_return(false)
      allow(ActiveStorage::Blob.service).to receive(:exist?).with(image_b.image_file.key).and_return(false)

      # With 1.5 MB limit and 3x 1MB images that count full size, we'd get 2 groups
      # But with unavailable images counting as 0, all 3 should fit in 1 group
      preview = packager.preview(max_bytes: 1.5.megabytes)

      expect(preview[:groups].length).to eq(1)
      expect(preview[:groups].first[:image_ids].length).to eq(3)
      expect(preview[:groups].first[:available_count]).to eq(1)
    end
  end

  specify 'writes an images.tsv manifest with correct columns' do
    image_a = FactoryBot.create(:tiny_random_image, image_file: named_png('a.png'))
    image_b = FactoryBot.create(:tiny_random_image, image_file: named_png('b.png'))

    packager = described_class.new(
      query_params: { image_id: [image_a.id, image_b.id] },
      project_id: project.id
    )

    group = packager.groups(max_bytes: 10.megabytes).first
    zip = FakeZip.new

    packager.stream(entries: group, zip_streamer: ->(&block) { block.call(zip) }, group_index: 0)

    manifest = zip.files['images-1.tsv']
    expect(manifest).to be_present

    lines = manifest.split("\n")
    expect(lines.first).to eq("image_id\tfilename\tfile_size_bytes\twidth\theight")

    expected_rows = group.map do |image|
      [
        image.id.to_s,
        Zaru.sanitize!(image.image_file.filename.to_s).to_s,
        image.image_file.byte_size.to_s,
        image.width.to_s,
        image.height.to_s
      ].join("\t")
    end

    expect(lines.drop(1)).to match_array(expected_rows)
  end

  specify 'disambiguates duplicate filenames in images.tsv' do
    image_a = FactoryBot.create(:tiny_random_image, image_file: named_png('shared.png'))
    image_b = FactoryBot.create(:tiny_random_image, image_file: named_png('shared.png'))

    packager = described_class.new(
      query_params: { image_id: [image_a.id, image_b.id] },
      project_id: project.id
    )

    group = packager.groups(max_bytes: 10.megabytes).first
    zip = FakeZip.new

    packager.stream(entries: group, zip_streamer: ->(&block) { block.call(zip) }, group_index: 0)

    manifest = zip.files['images-1.tsv']
    rows = manifest.split("\n").drop(1)
    filenames = rows.map { |row| row.split("\t")[1] }

    base_name = Zaru.sanitize!(image_a.image_file.filename.to_s)
    expect(filenames).to include(base_name)
    expect(filenames.find { |name| name != base_name }).to match(/\Ashared-\d+\.png\z/)
  end
end
