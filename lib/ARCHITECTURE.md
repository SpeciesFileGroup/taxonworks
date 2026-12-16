# Architecture

Conventions for where non-model Ruby code lives in `lib/`. `lib/` is autoloaded (Zeitwerk), so a file's path determines its constant, e.g. `lib/utilities/wikidata.rb` is `Utilities::Wikidata`.

Some subdirectories have their own conventions, read them when working there:
- Queries and filters: `lib/queries/ARCHITECTURE.md`
- Exports: `lib/export/ARCHITECTURE.md`
- Autoselects: `lib/autoselect/ARCHITECTURE.md`

Choose a location for a `lib/` library:
1. Wraps a third-party gem and maps its results onto TaxonWorks data? `lib/vendor/`
2. TW general purpose code with no Rails or model dependencies (including direct HTTP clients)? `lib/utilities/`
3. General purpose but needs ActiveSupport/Rails? `lib/utilities/rails/` # TODO: smells
4. Specific to feature subset? The relevant `lib/`subdirectory (e.g. `lib/queries/`, `lib/export/`)

## `lib/utilities/`
General purpose helpers that are agnostic to Rails and to TaxonWorks' models.

- NO Rails or ActiveSupport methods (e.g. use `s.to_s.strip.empty?`, not `s.blank?`)
- NO references to TaxonWorks models
- A file must load and work with plain Ruby (plus gems it requires explicitly), e.g. `bundle exec ruby -e 'require "./lib/utilities/wikidata"'`
- Namespace: `Utilities::<Name>`, usually module methods (`def self.method`)
- Specs: `spec/lib/utilities/<name>_spec.rb`
- Includes our own lightweight clients for external web services that we call directly (e.g. with Faraday) rather than through a dedicated gem, e.g. `Utilities::Wikidata`, `Utilities::Net`

### `lib/utilities/rails/`
The one exception: helpers that are otherwise general purpose but depend on Rails/ActiveSupport methods, e.g. `Utilities::Rails::Strings`. Prefer `lib/utilities/` if Rails can reasonably be avoided.

## `lib/vendor/`
Middle-layer wrappers between an existing external library (gem) and TaxonWorks.

- Every file wraps a specific third-party library, e.g. `Vendor::Serrano` (serrano gem), `Vendor::Nasturtium` (nasturtium gem), `Vendor::Biodiversity` (biodiversity gem)
- Name the wrapper after the library it wraps, not the service, i.e. `Vendor::<LibraryName>`
- Wrappers translate between the library's results and TaxonWorks (e.g. building `Source`, `CollectingEvent`, or `Protonym` instances), so they may use Rails and models
- Code that does not wrap an existing library does NOT belong here
- Specs: `spec/lib/vendor/<library_name>_spec.rb`, using VCR cassettes for network calls

