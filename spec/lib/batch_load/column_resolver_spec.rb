require 'rails_helper'

describe BatchLoad::ColumnResolver, type: :model do
  context '.boolean' do
    def resolve(value)
      BatchLoad::ColumnResolver.boolean({'is_original' => value}, 'is_original')
    end

    specify 'true values' do
      %w{t T true True TRUE 1}.each do |v|
        r = resolve(v)
        expect([v, r.item, r.error_messages]).to eq([v, true, []])
      end
    end

    specify 'false values' do
      %w{f F false False FALSE 0}.each do |v|
        r = resolve(v)
        expect([v, r.item, r.error_messages]).to eq([v, false, []])
      end
    end

    specify 'surrounding whitespace is ignored' do
      expect(resolve(' t ').item).to eq(true)
    end

    specify 'blank and missing are nil, not errors' do
      ['', '  ', nil].each do |v|
        r = resolve(v)
        expect([r.item, r.error_messages]).to eq([nil, []])
      end
      expect(BatchLoad::ColumnResolver.boolean({}, 'is_original').item).to be_nil
    end

    specify 'unrecognized value is an error' do
      r = resolve('yes')
      expect(r.item).to be_nil
      expect(r.error_messages).to eq(["Unrecognized is_original value 'yes'."])
    end
  end
end
