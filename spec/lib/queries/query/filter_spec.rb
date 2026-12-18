require 'rails_helper'

Dir.glob('lib/queries/**/filter.rb').each do |f|
  require_relative Rails.root + f
end

# Meta-tests
describe Queries::Query::Filter, type: [:model] do

  let(:query) { Queries::Query::Filter.new({}) }
  filters = ::Queries::Query::Filter.descendants

  # !! Careful, this is internal use only, involved
  # !! in things like Person filters across projects.
  specify '#project_id = false? / #only_project?' do
    a = ::Queries::Otu::Filter.new(project_id: false)
    expect(a.only_project?).to be_falsey
  end

  specify '#project_id = false' do
    a = ::Queries::Otu::Filter.new(project_id: false)
    expect(a.project_id).to eq([])
  end

  specify '#only_project?' do
    a = ::Queries::Otu::Filter.new({})
    expect(a.only_project?).to be_truthy # project_id is applied by default
  end

  specify '#only_project?' do
    a = ::Queries::Otu::Filter.new({})
    a.otu_id = 1
    expect(a.only_project?).to be_falsey # project_id is applied by default
  end

  context '#apply_venn' do
    let(:o1) { FactoryBot.create(:valid_otu, name: 'venn_otu_one') }
    let(:o2) { FactoryBot.create(:valid_otu, name: 'venn_otu_two') }
    let(:o3) { FactoryBot.create(:valid_otu, name: 'venn_otu_three') }

    specify '#apply_venn ab' do
      v = "http://127.0.0.1:3000/otus/filter.json?name=#{o2.name}&name_exact=true"
      a = ::Queries::Otu::Filter.new(otu_id: [o1.id, o2.id, o3.id], venn: v, venn_mode: :ab)
      expect(a.all).to contain_exactly(o2)
    end

    specify '#apply_venn #venn_mode a' do
      v = "http://127.0.0.1:3000/otus/filter.json?name=#{o2.name}&name_exact=true"
      a = ::Queries::Otu::Filter.new(otu_id: [o1.id, o2.id, o3.id], venn: v, venn_mode: :a)
      expect(a.all).to contain_exactly(o1, o3)
    end

    specify '#apply_venn #venn_mode b' do
      v = "http://127.0.0.1:3000/otus/filter.json?otu_id[]=#{o2.id}&otu_id[]=#{o3.id}"
      a = ::Queries::Otu::Filter.new(otu_id: [o1.id, o2.id], venn: v, venn_mode: :b)
      expect(a.all).to contain_exactly(o3)
    end

    specify '#apply_venn #venn_mode b multiply encoded' do
      v = "http://127.0.0.1:3000/otus/filter.json?otu_id%25255B%25255D=#{o2.id}&otu_id%25255B%25255D=#{o3.id}"
      a = ::Queries::Otu::Filter.new(otu_id: [o2.id], venn: v, venn_mode: :b)
      expect(a.all).to contain_exactly(o3)
    end

    specify '#venn_query includes b pagination by default' do
      v = "http://127.0.0.1:3000/otus/filter.json?otu_id[]=#{o1.id}&otu_id[]=#{o2.id}&otu_id[]=#{o3.id}&paginate=true&page=2&per=1"

      a = ::Queries::Otu::Filter.new(
        otu_id: [o1.id, o2.id, o3.id], venn: v, venn_mode: :a)
      expect(a.all).to contain_exactly(o1, o3)
    end

    specify '#apply_venn with a partial link' do
      v = "otu_id[]=#{o2.id}&otu_id[]=#{o3.id}"
      a = ::Queries::Otu::Filter.new(otu_id: [o1.id, o2.id], venn: v, venn_mode: :ab)
      expect(a.all).to contain_exactly(o2)
    end

    specify '#venn_query #venn_ignore_pagination' do
      v = "http://127.0.0.1:3000/otus/filter.json?otu_id[]=#{o1.id}&otu_id[]=#{o2.id}&paginate=true&page=2&per=1"

      a = ::Queries::Otu::Filter.new(
        otu_id: [o1.id, o2.id, o3.id],
        venn: v, venn_mode: :a, venn_ignore_pagination: true
      )
      expect(a.all).to contain_exactly(o3)
    end
  end

  context 'order_by' do
    context 'order_by: :match_identifiers' do
      let(:query) { Queries::CollectionObject::Filter.new({}) }

      let!(:namespace) { FactoryBot.create(:valid_namespace) }

      let!(:co1) { Specimen.create! }
      let!(:co2) { Specimen.create! }
      let!(:co3) { Specimen.create! }

      let!(:id1) do
        Identifier::Local::CatalogNumber.create!(
          namespace: namespace,
          identifier: '111',
          identifier_object: co1
        )
      end

      let!(:id2) do
        Identifier::Local::CatalogNumber.create!(
          namespace: namespace,
          identifier: '222',
          identifier_object: co2
        )
      end

      let!(:id3) do
        Identifier::Local::CatalogNumber.create!(
          namespace: namespace,
          identifier: '333',
          identifier_object: co3
        )
      end

      before do
        query.match_identifiers_type = 'identifier'
        query.match_identifiers = [
          "#{namespace.short_name} 222",
          'not this one',
          "#{namespace.short_name} 111",
          "#{namespace.short_name} 333"
        ].join(',')

        query.order_by = :match_identifiers
      end

      specify 'orders results to match the order of match_identifiers' do
        expect(query.all.to_a).to eq [co2, co1, co3] # ordered
      end

      specify 'can be counted without raising (regression check)' do
        expect(query.all.count).to eq 3
      end

      specify 'returns an object whose identifiers match several values once, at the first' do
        Identifier::Local::RecordNumber.create!(
          namespace: namespace,
          identifier: '444',
          identifier_object: co1
        )
        query.match_identifiers = [
          "#{namespace.short_name} 222",
          "#{namespace.short_name} 111",
          "#{namespace.short_name} 333",
          "#{namespace.short_name} 444" # also co1
        ].join(',')

        expect(query.all.to_a).to eq [co2, co1, co3]
        expect(query.all.count).to eq 3
      end

      specify 'orders results with match_identifiers_caseless false' do
        id1.update!(identifier: 'A111')
        query.match_identifiers = [
          "#{namespace.short_name} 333",
          "#{namespace.short_name.upcase} 222", # wrong case, not matched
          "#{namespace.short_name} A111"
        ].join(',')
        query.match_identifiers_caseless = false

        expect(query.all.to_a).to eq [co3, co1]
      end

      context 'with match_identifiers_partial' do
        before do
          query.match_identifiers = [
            "#{namespace.short_name} 22",
            'not this one',
            "#{namespace.short_name} 11",
            "#{namespace.short_name} 33"
          ].join(',')
          query.match_identifiers_partial = true
        end

        specify 'orders results by the first listed value each matches' do
          expect(query.all.to_a).to eq [co2, co1, co3]
        end

        specify 'returns an object matching several values once' do
          Identifier::Local::RecordNumber.create!(
            namespace: namespace,
            identifier: '3311',
            identifier_object: co1
          )
          expect(query.all.to_a).to eq [co2, co1, co3]
        end

        specify 'orders objects matching the same value by id' do
          co4 = Specimen.create!
          Identifier::Local::CatalogNumber.create!(
            namespace: namespace,
            identifier: '2222',
            identifier_object: co4
          )
          # Updating co2's identifier moves its row after co4's on disk
          id2.update!(identifier: '2220')

          expect(query.all.to_a).to eq [co2, co4, co1, co3]
        end
      end
    end
  end

  context '.params_from_link' do
    {
      'http://127.0.0.1:3000/tasks/sources/filter?author=Smith&year_start=1990' =>
        { 'author' => 'Smith', 'year_start' => '1990' },
      '/sources.json?author=Smith' => { 'author' => 'Smith' },
      '?author=Smith' => { 'author' => 'Smith' },
      'author=Smith' => { 'author' => 'Smith' },
      '  author=Smith  ' => { 'author' => 'Smith' },
      'source_id[]=1&source_id[]=2' => { 'source_id' => ['1', '2'] },
      'source_id%5B%5D=1&source_id%5B%5D=2' => { 'source_id' => ['1', '2'] },
      'source_id%25255B%25255D=1' => { 'source_id' => ['1'] },
      'otu_query[name]=Aus' => { 'otu_query' => { 'name' => 'Aus' } },
      # a value's own escapes are decoded once
      'title=Fleas%20%26%20Ticks' => { 'title' => 'Fleas & Ticks' },
      'title=100%25&author=Smith%20J' => { 'title' => '100%', 'author' => 'Smith J' },
      'x=100%25' => { 'x' => '100%' },
      'identifier=AB%25CD' => { 'identifier' => 'AB%CD' },
      # multi-encoded brackets beside a value's own escapes
      'source_id%25255B%25255D=3&title=Aus%20bus' => { 'source_id' => ['3'], 'title' => 'Aus bus' },
      '/tasks/sources/filter?author=Smith#results' => { 'author' => 'Smith' },
      'https://example.org/tasks/sources/filter' => {},
      'tasks/sources/filter' => {},
      '' => {},
      nil => {}
    }.each do |link, params|
      specify link.inspect do
        expect(::Queries::Query::Filter.params_from_link(link)).to eq(params)
      end
    end
  end

  # As the filter's diff mode sends it: the pasted link through encodeURI.
  specify '#venn_query reads a link encoded once more' do
    pasted = '/tasks/sources/filter?title=Aus%20bus&source_id[]=3'
    venn = ::Queries::Source::Filter.new(venn: ERB::Util.url_encode(pasted)).send(:venn_query)
    expect([venn.title, venn.source_id]).to eq(['Aus bus', ['3']])
  end

  context '.from_link' do
    let!(:s1) { FactoryBot.create(:valid_source_bibtex, title: 'Fleas of Indiana') }
    let!(:s2) { FactoryBot.create(:valid_source_bibtex, title: 'Mites of Ohio') }

    specify 'a filter of the link\'s params' do
      f = ::Queries::Source::Filter.from_link("/tasks/sources/filter?source_id[]=#{s1.id}")
      expect(f.all).to contain_exactly(s1)
    end

    specify 'pagination is ignored by default' do
      f = ::Queries::Source::Filter.from_link(
        "source_id[]=#{s1.id}&source_id[]=#{s2.id}&paginate=true&per=1&page=2"
      )
      expect(f.all).to contain_exactly(s1, s2)
    end

    specify 'pagination can be kept' do
      f = ::Queries::Source::Filter.from_link(
        "source_id[]=#{s1.id}&source_id[]=#{s2.id}&paginate=true&per=1&page=2",
        ignore_pagination: false
      )
      expect(f.all.count).to eq(1)
    end

    specify 'nil without parameters for the filter' do
      expect(::Queries::Source::Filter.from_link('/tasks/sources/filter')).to be_nil
      expect(::Queries::Source::Filter.from_link('per=50&page=2')).to be_nil
      expect(::Queries::Source::Filter.from_link('collecting_event_id=3')).to be_nil
    end
  end

  context 'venn param preservation' do
    specify 'venn params are preserved in filter params hash' do
      v = 'http://127.0.0.1:3000/otus/filter.json?name=Ant'
      q = ::Queries::Otu::Filter.new(
        otu_id: [1, 2],
        venn: v,
        venn_mode: 'ab',
        venn_ignore_pagination: true
      )

      expect(q.params[:venn]).to eq(v)
      expect(q.params[:venn_mode]).to eq('ab')
      expect(q.params[:venn_ignore_pagination]).to be_truthy
    end

    specify 'venn params are preserved when filter is reconstructed' do
      v = 'http://127.0.0.1:3000/otus/filter.json?name=Ant'
      q = ::Queries::Otu::Filter.new(
        otu_id: [1, 2],
        venn: v,
        venn_mode: 'a',
        venn_ignore_pagination: false
      )

      # Reconstruct filter from params (as done in batch_by_filter_scope, e.g.).
      reconstructed = ::Queries::Query::Filter.instantiated_base_filter(
        { 'otu_query' => q.params }
      )

      expect(reconstructed.venn).to eq(v)
      expect(reconstructed.venn_mode).to eq(:a)
      expect(reconstructed.venn_ignore_pagination).to be_falsey
    end

    specify 'venn params work with ActionController::Parameters' do
      v = 'http://127.0.0.1:3000/otus/filter.json?name=Ant'
      p = ActionController::Parameters.new(
        otu_query: {
          otu_id: [1, 2],
          venn: v,
          venn_mode: 'ab',
          venn_ignore_pagination: 'true'
        }
      )

      q = ::Queries::Query::Filter.instantiated_base_filter(p)

      expect(q.venn).to eq(v)
      expect(q.venn_mode).to eq(:ab)
      expect(q.venn_ignore_pagination).to be_truthy
      expect(q.params[:venn]).to eq(v)
    end

    specify 'venn params are preserved in nested subqueries' do
      otu_venn = 'http://127.0.0.1:3000/otus/filter.json?name=Formicidae'

      q = ::Queries::CollectionObject::Filter.new(
        collection_object_id: [1, 2, 3],
        otu_query: {
          otu_id: [10, 20],
          venn: otu_venn,
          venn_mode: 'ab',
          venn_ignore_pagination: true
        }
      )

      expect(q.otu_query.venn).to eq(otu_venn)
      expect(q.otu_query.venn_mode).to eq(:ab)
      expect(q.otu_query.venn_ignore_pagination).to be_truthy
    end

    specify 'venn params are preserved in nested subqueries params hash' do
      otu_venn = 'http://127.0.0.1:3000/otus/filter.json?name=Formicidae'

      q = ::Queries::CollectionObject::Filter.new(
        collection_object_id: [1, 2, 3],
        otu_query: {
          otu_id: [10, 20],
          venn: otu_venn,
          venn_mode: 'ab',
          venn_ignore_pagination: true
        }
      )

      expect(q.otu_query.params[:venn]).to eq(otu_venn)
      expect(q.otu_query.params[:venn_mode]).to eq('ab')
      expect(q.otu_query.params[:venn_ignore_pagination]).to be_truthy
    end

    specify 'venn params in subqueries survive reconstruction' do
      # Test that venn on subqueries survives the serialization/reconstruction cycle
      otu_venn = 'http://127.0.0.1:3000/otus/filter.json?name=Formicidae'

      q = ::Queries::CollectionObject::Filter.new(
        collection_object_id: [1, 2, 3],
        otu_query: {
          otu_id: [10, 20],
          venn: otu_venn,
          venn_mode: 'ab',
          venn_ignore_pagination: false
        }
      )

      reconstructed = ::Queries::Query::Filter.instantiated_base_filter(
        { 'collection_object_query' => q.params }
      )

      # Nested otu_query should still have venn params.
      expect(reconstructed.otu_query.venn).to eq(otu_venn)
      expect(reconstructed.otu_query.venn_mode).to eq(:ab)
      expect(reconstructed.otu_query.venn_ignore_pagination).to be_falsey
    end
  end

  specify '#venn_query' do
    v = 'http://127.0.0.1:3000/otus/filter.json?per=50&name=Ant&extend%5B%5D=taxonomy&page=1'

    q = ::Queries::Otu::Filter.new({})
    q.venn = v
    expect(q.venn_query.class).to eq(::Queries::Otu::Filter)
  end

  specify '#venn_query params includes pagination params by default' do
    v = 'http://127.0.0.1:3000/otus/filter.json?per=50&name=Ant&extend%5B%5D=taxonomy&page=1&paginate=true'

    q = ::Queries::Otu::Filter.new({})
    q.venn = v
    b = q.venn_query
    expect(b.params).to eq({name: 'Ant', paginate: 'true', page: '1', per: '50'})
  end

  specify '#venn_query #venn_ignore_pagination=true' do
    v = 'http://127.0.0.1:3000/otus/filter.json?per=50&name=Ant&extend%5B%5D=taxonomy&page=1&paginate=true'

    q = ::Queries::Otu::Filter.new({
      venn: v,
      venn_ignore_pagination: 'true'
    })
    b = q.venn_query
    expect(b.params).to eq({name: 'Ant'})
  end

  specify '#venn_mode 0' do
    query.venn_mode = 'ab'
    expect(query.venn_mode).to eq(:ab)
  end

  specify '#venn_mode 1' do
    query.venn_mode = 'a'
    expect(query.venn_mode).to eq(:a)
  end

  specify '#venn_mode 2' do
    query.venn_mode = 'x'
    expect(query.venn_mode).to eq(nil)
  end

  specify '.instantiated_base_filter 1' do
    p = ActionController::Parameters.new(otu_query: {}, foo: :bar)
    expect(Queries::Query::Filter.instantiated_base_filter(p).referenced_klass).to eq(::Otu)
  end

  specify '.instantiated_base_filter 1' do
    p = ActionController::Parameters.new(otu_query: {otu_id: [1,2,3]}, foo: :bar)
    expect(Queries::Query::Filter.instantiated_base_filter(p).otu_id).to eq([1,2,3])
  end

  specify '.instantiated_base_filter params 1 ' do
    p = ActionController::Parameters.new(collecting_event_query: {wildcard_attribute: 'verbatim_locality'})
    expect(Queries::Query::Filter.instantiated_base_filter(p).params).to include(:wildcard_attribute)
  end

  specify '.instantiated_base_filter params 2 ' do
    p = ActionController::Parameters.new(collecting_event_query: {wildcard_attribute: ['verbatim_locality']})
    expect(Queries::Query::Filter.instantiated_base_filter(p).params).to include(:wildcard_attribute)
  end

  specify '.base_filter 1' do
    p = ActionController::Parameters.new(collection_object_query: {}, foo: :bar)
    expect(Queries::Query::Filter.base_filter(p)).to eq(::Queries::CollectionObject::Filter)
  end

  specify '.base_filter 1' do
    p = ActionController::Parameters.new(collection_object_query: { otu_query: {}}, foo: :bar)
    expect(Queries::Query::Filter.base_filter(p)).to eq(::Queries::CollectionObject::Filter)
  end

  specify '#disable_paging' do
    o1 = FactoryBot.create(:valid_otu)
    o2 = FactoryBot.create(:valid_otu)

    a = ::Queries::Otu::Filter.new(
      otu_id: [o1.id, o2.id], paginate: true, per: 1, page: 1
    )
    a.disable_paging
    expect(a.paginate).to be_falsey
    expect(a.all.count).to eq(2)
  end

  specify '#disable_paging .set_paging' do
    o1 = FactoryBot.create(:valid_otu)
    o2 = FactoryBot.create(:valid_otu)

    a = ::Queries::Otu::Filter.new(
      otu_id: [o1.id, o2.id], paginate: true, per: 1, page: 2
    )
    state = a.disable_paging
    q = a.all
    q = a.class.set_paging(q, state)

    expect(q.current_page).to be(2)
    expect(q.limit_value).to be(1) # per
    expect(q.count).to eq(1)
  end

  # An ignored nested query would leave the filter unscoped (e.g. a batch
  # update touching every record in the project), so nesting problems raise.
  context 'nested query problems' do
    specify 'unregistered nested query raises (ActionController::Parameters)' do
      expect {
        ::Queries::DataAttribute::Filter.new(ActionController::Parameters.new(image_query: { image_id: [1] }))
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    specify 'unregistered nested query raises (Hash)' do
      expect {
        ::Queries::DataAttribute::Filter.new(image_query: { image_id: [1] })
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    specify 'unregistered deeper nested query raises' do
      expect {
        ::Queries::DataAttribute::Filter.new(
          ActionController::Parameters.new(otu_query: { image_query: { image_id: [1] }, otu_id: [1] })
        )
      }.not_to raise_error # otu <- image is registered

      expect {
        ::Queries::DataAttribute::Filter.new(
          ActionController::Parameters.new(source_query: { loan_query: { loan_id: [1] } })
        )
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    specify 'multiple nested queries at one level raise (ActionController::Parameters)' do
      expect {
        ::Queries::DataAttribute::Filter.new(
          ActionController::Parameters.new(otu_query: { otu_id: [1] }, source_query: { source_id: [1] })
        )
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    specify 'multiple nested queries at one level raise (Hash)' do
      expect {
        ::Queries::DataAttribute::Filter.new(otu_query: { otu_id: [1] }, source_query: { source_id: [1] })
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    # Tag has no SUBQUERIES entry, i.e. accepts no nested query.
    specify 'nested query to a filter with no SUBQUERIES entry raises (ActionController::Parameters)' do
      expect {
        ::Queries::Tag::Filter.new(ActionController::Parameters.new(otu_query: { otu_id: [1] }))
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    specify 'nested query to a filter with no SUBQUERIES entry raises (Hash)' do
      expect {
        ::Queries::Tag::Filter.new(otu_query: { otu_id: [1] })
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    # Batch entry points pick their scope with base_query_name; ignoring a
    # second top-level query would run the batch without that scope.
    specify '.base_query_name raises on more than one top-level query' do
      expect {
        ::Queries::Query::Filter.base_query_name(otu_query: { otu_id: [1] }, collection_object_query: { collection_object_id: [1] })
      }.to raise_error(TaxonWorks::Error::NestedQuery)
    end

    specify '.base_query_name returns the single top-level query' do
      expect(::Queries::Query::Filter.base_query_name(otu_query: { otu_id: [1] }, mode: 'add')).to eq(:otu_query)
    end

    specify 'registered nested query is applied' do
      a = ::Queries::DataAttribute::Filter.new(ActionController::Parameters.new(otu_query: { otu_id: [1] }))
      expect(a.otu_query.otu_id).to eq([1])
    end
  end

  context 'api excluded params' do
    specify 'are not permitted at the top level' do
      a = ::Queries::Person::Filter.new(ActionController::Parameters.new(api: true, regex: '^A'))
      expect(a.regex).to eq(nil)
    end

    specify 'are not permitted in a nested query' do
      a = ::Queries::DataAttribute::Filter.new(
        ActionController::Parameters.new(api: true, person_query: { regex: '^A', person_id: [1] })
      )
      expect(a.person_query.regex).to eq(nil)
      expect(a.person_query.person_id).to eq([1])
    end

    specify 'are permitted in a nested query when not api' do
      a = ::Queries::DataAttribute::Filter.new(
        ActionController::Parameters.new(person_query: { regex: '^A' })
      )
      expect(a.person_query.regex).to eq('^A')
    end
  end

  context 'PARAMS defined' do
    filters.each do |f|
      specify "#{f.name}" do
        expect(f.const_defined?('PARAMS')).to be_truthy
      end
    end
  end

  # Check that the query cross-referencing in SUBQUERY has
  # corresponding query facets in the filters.
  #
  # Inverse of below
  context 'SUBQUERY reference of _query_facet present in filter' do
    ::Queries::Query::Filter::SUBQUERIES.each do |k,v|
      k = ::Queries::Query::Filter::FILTER_QUERIES[(k.to_s + '_query').to_sym].constantize
      next if k.name =~ /Image|Source|DataAttribute|Observation/ # Queries are dynamically added in these filters, and have no corresponding method name
      v.each do |t|
        specify "#{k.name}: #{t}" do
          m = (t.to_s + '_query_facet' ).to_sym
          expect(k.new({}).respond_to?(m)).to be_truthy
        end
      end
    end
  end

  # Check that the query methods in filters have
  # corresponding references in SUBQUERY
  # Inverse of above
  context '_query_facet referenced in SUBQUERIES' do
    filters.each do |f|
      f.new({}).public_methods(false).select{|a| a.to_s =~ /_query_facet/}.each do |m|
        next if m.to_s =~ /base_/

        specify "#{f}: #{m}" do
          v = m.to_s.gsub(/_query_facet/, '').to_sym
          expect( ::Queries::Query::Filter::SUBQUERIES[f.base_name.to_sym]).to include( v )
        end
      end
    end
  end

  context 'app/javascript/**/filter/links/<Model>.js matches content of SUBQUERIES' do
    Dir.glob('app/javascript/**/filter/links/*.js').each do |file|
      n = file.split('/').last
      next unless n =~ /^[A-Z]/ # Constants start with a capital
      # TaxonNameRelationship sends to TaxonName in 3 different ways.
      next if ['TaxonNameRelationship.js'].include?(n)

      # puts n

      filter_name = n.split('.').first.tableize.singularize.to_sym

      models = File.read(file)
      models =~ /.*\[(.*)\]/m
      query_names = $1.split(',').map(&:strip).select{|a| a.present?}.collect{|a| a.gsub('FILTER_', '').downcase.to_sym}

      # Ensure all Model.js constants match what is asserted in SUBQUERIES
      specify "#{n}" do
        a = *::Queries::Query::Filter.inverted_subqueries[filter_name]
        a.delete(:biological_associations_graph) if a # There is no BiologicalAssociationsGraph UI
        a.delete(:data_attribute) if a # etc
        a.delete(:controlled_vocabulary_term) if a
        a.delete(:conveyance) if a # There is no depiction filter
        a.delete(:depiction) if a # There is no depiction filter

        expect( query_names ).to contain_exactly( *a )
      end
    end
  end

  context '<model>_id present in filter' do
    filters.each do |f|
      specify "#{f.name}" do
        m = (f.base_name + '_id').to_sym
        expect(f.new({}).send(m)).to eq([])
      end
    end
  end

end
