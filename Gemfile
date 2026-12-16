source 'https://rubygems.org'

gem 'rack-cors', '~> 3.0', require: 'rack/cors'

ruby '>= 3.3', '< 4.1.0'

gem 'rake', '~> 13.0'
gem 'rails', '~> 8.1.0'
gem 'pg', '~> 1.1'
gem 'activerecord-postgis-adapter', '~> 11.0'

# Rails.cache and Action Cable adapters, see config/cache.yml, config/cable.yml
gem 'solid_cache', '~> 1.0'
gem 'solid_cable', '~> 3.0'

gem 'bootsnap', require: false

gem 'rdf', '~> 3.3'

# System
gem 'thor', '~> 1.2'
gem 'rubyzip', '~> 3.2'
gem 'zip_tricks', '~> 5.6'
gem 'daemons', '~> 1.4.1'
gem 'tzinfo-data', '~> 1.2019'
gem 'psych', '~> 5.1'
gem 'rmagick', '~> 6.0'
gem 'roo', '~> 3.0'

gem 'csv', '~> 3.2'

gem 'net-smtp', '~> 0.4'
gem 'mail', '~> 2.8', '>= 2.8.1'
gem 'matrix', '~> 0.4.2'

gem 'json', '>= 2.21.2', '< 3.0' # TODO: Remove this line when compatibility is guaranteed

# Geo
gem 'ffi-geos', '~> 2.5.0'
gem 'rgeo', '~> 3.1'
gem 'rgeo-geojson', '~> 2.1', '>= 2.1.1'
gem 'rgeo-proj4', '~> 5.0'
gem 'rgeo-shapefile', '~> 3.0'

gem 'postgresql_cursor', '~> 0.6.1'

# translate for geo
gem 'gpx', '~> 1.2'

# API/controllers
gem 'jbuilder', '~> 2.7'
gem 'responders', '~> 3.0' # Used?!
gem 'addressable', '~> 2.8'

# Email
gem 'exception_notification', '~> 5.0', '>= 5.0.1'

# Models
gem 'bcrypt', '~> 3.1.11'
gem 'closure_tree', '~> 9.0'

gem 'delayed_job_active_record', '~> 4.1.3'

# TODO: updating to 5.0 causes "NoMethodError: undefined method `has_attached_file' for Image:Class"
# This is likely not the real propegated error, see similar https://github.com/Shopify/bootsnap/issues/218
# version 6 beta out now

gem 'validates_timeliness', '~> 8.0' # , '>= 4.1.1'

gem 'rack', '~> 3.2'

gem 'paper_trail', '~> 17.0'

gem 'acts_as_list', '~> 1.0'
gem 'modularity', '~> 3.2' # Shared::RandomTokenFields `as_traits`

gem 'kt-paperclip', '~> 7.2'

# gem 'paperclip', github: 'LocoDelAssembly/paperclip', branch: 'migration-fix' # gem 'paperclip', '~> 6.1.0'
gem 'paperclip-meta', github: 'LocoDelAssembly/paperclip-meta', branch: 'kt-paperclip'

gem 'shortener', '~> 1.0'
gem 'rails_or', '~> 1.1.8'

# javascript
gem 'sprockets-rails', '~> 3.5' # UPDATE TODO
gem 'sprockets', '~> 4.2'
gem 'sprockets-es6', '~> 0.9.2', require: 'sprockets/es6'
gem 'terser', '~> 1.2'

gem 'jquery-rails', '~> 4.4'
gem 'jquery-ui-rails', git: 'https://github.com/jquery-ui-rails/jquery-ui-rails.git' # '~> 6.0.1'
gem 'rails-jquery-autocomplete', '~> 1.0.3'

gem 'turbolinks', '~> 5.2.0'
gem 'jquery-turbolinks', '~> 2.1'
gem 'shakapacker', '10.3.2'
# rack-proxy >= 1.0 added an SSRF guard requiring allow_dynamic_backend: true,
# which shakapacker 10.3.0's DevServerProxy doesn't pass, so every /packs/*
# request 502s in development. Pin until shakapacker opts in upstream.
gem 'rack-proxy', '< 1.0'

# BibTeX handling
gem 'csl', '~> 2.0'
gem 'bibtex-ruby', '~> 6.0'
gem 'citeproc-ruby', '~> 2.0'
gem 'csl-styles', '~> 2.1.0'
gem 'serrano', '~> 1.4'
# gem 'latex-decode', '~> 0.2.2'
gem 'pdf-reader', '~> 2.2'
gem 'prawn', '~> 2.5.0'

# UI/UX
gem 'chartkick', '~> 5.0'
gem 'groupdate', '~> 6.4'
gem 'dropzonejs-rails', '~> 0.8.1'
gem 'kaminari', '~> 1.2.0'
gem 'best_in_place', git: 'https://github.com/mmotherwell/best_in_place'
gem 'redcarpet', '~> 3.4'
gem 'sassc-rails', '~> 2.1.0'
gem 'waxy', '~> 0.1.1'
gem 'rgb', '~> 0.1'

# Drawing
gem 'rqrcode', github:'mjy/rqrcode', branch: 'taxonworks'
gem 'barby', '~> 0.6.8'
gem 'ruby-graphviz', '~> 1.2.5', require: false

# Sound
gem 'wahwah', '~> 1.6.6'

# "Bio" and SFG gems
gem 'taxonifi', '~> 0.6.1'
gem 'sqed', '~> 0.8.3'
gem 'dwc_agent', '~> 3.0'
gem 'dwc-archive', github: 'LocoDelAssembly/dwc-archive', branch: 'overhaul', require: 'dwc_archive' # '~> 1.1', '>= 1.1.2'
gem 'biodiversity', '~> 6.1.0'
gem 'ruby-units', '~> 4.1.0', require: 'ruby_units/namespaced'

gem 'colrapi', '~> 0.1.1'
gem 'hookkaido', '~> 0.1.1'

gem 'nasturtium', '>= 0.1.2'

# Nexus
gem 'nexus_parser', '~> 1.2.2'

# Global Names
gem 'gnfinder', '>= 1.0.4'

# Minor Utils/helpers
gem 'amazing_print', '~> 3.0'
gem 'chronic', '~> 0.10.2'
gem 'chunky_png', '~> 1.4.0'
gem 'indefinite_article', '~> 0.2.4'
gem 'logic_tools'
gem 'logical_query_parser'
gem 'namecase', '~> 2.0'
gem 'rainbow', '~> 3.0'
gem 'zaru', '~> 1.0'

# Export
gem 'asciidoctor', '~> 2.0'
# gem 'asciidoctor-epub3', '~> 1.5'

# www
gem 'wikidata-client', '~> 0.1.0', require: 'wikidata'

# Maintenance
gem 'parallel', '~> 1.23'
gem 'ruby-progressbar', '~> 1.11'

group :test, :development do
  gem 'byebug', '~> 13.0', {}.merge(ENV['RM_INFO'] ? {require: false} : {})
  gem 'factory_bot_rails', '~> 6.5'
  gem 'faker', '~> 3.2'
  gem 'pp_sql'
  gem 'puma', '~> 8.0'
  gem 'rspec-activemodel-mocks', '~> 1.1.0'
  gem 'rspec-rails', '~> 8.0'
  gem 'selenium-webdriver', '~> 4.6', '>= 4.6.1'

  # Optional Solid Cache/Cable database, see TW_SOLID_DB in config/database.yml.example
  gem 'sqlite3', '~> 2.1'
end

gem 'parallel_tests', group: [:development, :test]

group :development do
  # gem "ruby-lsp", "~> 0.4.1", require: false
  # gem 'tunemygc'
  gem 'better_errors', '~> 2.9'
  gem 'binding_of_caller'
  gem 'brakeman', '~> 8.1',  require: false
  gem 'guard-rspec', '~> 4.7.3', require: false
  gem 'rubocop', '~> 1.20'
  gem 'rubocop-faker', '~> 1.3'
  gem 'rubocop-performance', '~> 1.10'
  gem 'rubocop-rails', '~> 2.34'
  gem 'rubocop-rspec', '~> 3.9'
  gem 'ruby-prof', '~> 2.0'
  gem 'seedbank', '~> 0.5.0'
  gem 'spring-commands-rspec', '~> 1.0.4'
  gem 'thruster'
  gem 'web-console', '~> 4.0', '>= 4.0.1'
end

group :doc do
  gem 'sdoc', '~> 2.6', require: false
end

group :test do
  gem 'capybara', '~> 3.18'

  gem 'simplecov', '~> 1.3.0', require: false
  gem 'simplecov-cobertura', '~> 4.0', require: false

  gem 'database_cleaner', '~> 2.0'
  gem 'database_cleaner-active_record', '2.2.1' # TODO: Remove when instability issues are solved
  gem 'os', '~> 1.0', '>= 1.0.1'
  gem 'rails-controller-testing', '~> 1.0.2'
  gem 'rspec', '~> 3.6'
  gem 'timecop', '~> 0.9.1'
  gem 'vcr', '~> 6.0'
  gem 'webmock', '~> 3.8'
end

group :production do
  # gem 'execjs', '~> 2.8.1' - from babel, no need to force here.
  gem 'passenger', '~> 6.1.0'
end
