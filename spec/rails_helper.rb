if !ENV['NO_COVERAGE_REPORT'] && ENV['CI']
  require 'simplecov'
  require 'simplecov-cobertura'
  SimpleCov.formatters = [SimpleCov::Formatter::HTMLFormatter, SimpleCov::Formatter::CoberturaFormatter]
  SimpleCov.start do
    # Keep the pre-1.0 coverage scope, including spec and test helpers.
    remove_filter %r{\A(test|features|spec|autotest)/}
  end
end

ENV['RAILS_ENV'] ||= 'test'

require_relative '../config/environment'

ActiveRecord::Migration.check_all_pending!
ActiveRecord::Migration.maintain_test_schema!

require 'amazing_print'
require 'rspec/rails'
require 'spec_helper'
include ActionDispatch::TestProcess

# TODO: this is all kinds of fragile and terrible. Potential fix:
# * [ ] Use FactoryBot not FactoryBotRails
# * [ ] Work backwards with dependencies for a more explicit/logical approach

# Commenting this out does not prevent initialization
Dir[Rails.root.join('spec/support/**/*.rb')].sort.reverse.each { |f| require f }

ApplicationRecord.connection.tables.each { |t| ApplicationRecord.connection.reset_pk_sequence!(t) }

FactoryBot.use_parent_strategy = false
