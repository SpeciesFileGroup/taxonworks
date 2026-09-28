require 'rails_helper'

RSpec.describe ProjectUnification::SpecialHandlers::ImageHandler, type: :model do
  let(:source_project) { FactoryBot.create(:valid_project) }
  let(:target_project) { Project.find(Current.project_id) }

  let(:file) { Rails.root + 'spec/files/images/tiny.png' }

  let!(:target_image) { FactoryBot.create(:valid_image) }
  let!(:source_duplicate) do
    Image.create!(image_file: Rack::Test::UploadedFile.new(file, 'image/png'), project_id: source_project.id)
  end
  let!(:source_unique) { FactoryBot.create(:tiny_random_image, project_id: source_project.id) }

  let(:handler) do
    described_class.new(source_project_id: source_project.id, target_project_id: target_project.id)
  end

  specify 'finds duplicates by file checksum' do
    result = handler.migrate
    expect(result[:duplicates_found]).to contain_exactly(
      { source_id: source_duplicate.id, target_id: target_image.id, fingerprint: target_image.sha }
    )
  end

  specify 'registers duplicates for merging' do
    result = handler.migrate
    expect(result[:merge_registry]).to contain_exactly(
      { model: 'Image', renamed_id: source_duplicate.id, target_id: target_image.id }
    )
  end

  specify 'moves all source images' do
    expect(handler.migrate[:migrated]).to eq(2)
    expect(Image.where(project_id: target_project.id).count).to eq(3)
  end
end
