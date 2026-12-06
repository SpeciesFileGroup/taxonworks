require 'rails_helper'

describe TaxonNameRelationship, type: :model, group: [:nomenclature] do
  include ActiveJob::TestHelper
  include_context 'iczn relationship hierarchy'

  let(:taxon_name_relationship) { TaxonNameRelationship.new }

  specify 'dwc_occurrences hooks' do
    t = FactoryBot.create(:relationship_species, parent: genus)

    s = Specimen.create
    td = FactoryBot.create(:valid_taxon_determination, otu: FactoryBot.create(:valid_otu, taxon_name: t), taxon_determination_object: s)


    perform_enqueued_jobs

    expect(s.dwc_occurrence.reload.scientificName).to eq(t.cached_name_and_author_year)

    r1 = FactoryBot.create(:taxon_name_relationship, subject_taxon_name: t, object_taxon_name: species, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym')

    perform_enqueued_jobs

    expect(s.dwc_occurrence.reload.scientificName).to eq(species.cached_name_and_author_year)

    # Back the other way
    r1.destroy!

    perform_enqueued_jobs
    expect(s.dwc_occurrence.reload.scientificName).to eq(t.cached_name_and_author_year)
  end

  context 'required attributes' do
    specify 'subject (TaxonName)' do
      expect(taxon_name_relationship.subject_taxon_name = Protonym.new).to be_truthy
    end

    specify 'object (TaxonName)' do
      expect(taxon_name_relationship.object_taxon_name = Protonym.new).to be_truthy
    end

    specify 'type' do
      expect(taxon_name_relationship).to respond_to (:type)
    end

    specify 'respond to .assignmet_method' do
      TaxonNameRelationship.descendants.each do |klass|
        a  = ''
        if klass.respond_to?(:assignment_method)
          unless klass.respond_to?(:inverse_assignment_method)
            a += klass.to_s + ', '
          end
        end
        expect(a).to eq('')
      end
    end

    specify 'missing and duplicate NOMEN_URI' do
      nomen_uris = []
      TaxonNameRelationship.descendants.each do |klass|
        if klass.name =~ /::(Icn|Iczn)::/
          uri = klass.nomen_uri
          expect(uri.empty?).to be_falsey, "NOMEN_URI for #{klass.name} is empty!"
          expect(nomen_uris.include?(uri)).to be(false), "#{uri} from #{klass.name} is duplicated!"
          expect(uri).to match(/^http:\/\/purl\.obolibrary\.org\/obo\/NOMEN\/?/), "#{uri} from #{klass.name} is invalid!"
          nomen_uris.push uri
        end
      end
    end
  end

  context 'associations' do
    specify 'disjoint_taxon_name_relationships' do
      TAXON_NAME_RELATIONSHIPS.each do |r|
        r1 = r.disjoint_taxon_name_relationships.collect { |i| i.to_s }
        r1 = ['string'] + r1
        r1 = r1.collect { |i| i.class.to_s }.uniq
        expect(r1.first).to eq('String')
        expect(r1.size).to eq(1)
      end
    end

    specify 'disjoint_subject_classes' do
      TAXON_NAME_RELATIONSHIPS.each do |r|
        r1 = r.disjoint_subject_classes.collect { |i| i.to_s }
        r1 = ['string'] + r1
        r1 = r1.collect { |i| i.class.to_s }.uniq
        expect(r1.first).to eq('String')
        expect(r1.size).to eq(1)
      end
    end

    specify 'disjoint_object_classes' do
      TAXON_NAME_RELATIONSHIPS.each do |r|
        r1 = r.disjoint_object_classes.collect { |i| i.to_s }
        r1 = ['string'] + r1
        r1 = r1.collect { |i| i.class.to_s }.uniq
        expect(r1.first).to eq('String')
        expect(r1.size).to eq(1)
      end
    end

    specify 'valid_object_ranks' do
      TAXON_NAME_RELATIONSHIPS.each do |r|
        r1 = r.valid_object_ranks.collect { |i| i.to_s }
        r1 = ['string'] + r1
        r1 = r1.collect { |i| i.class.to_s }.uniq
        expect(r1.first).to eq('String')
        expect(r1.size).to eq(1)
      end
    end

    specify 'valid_subject_ranks' do
      TAXON_NAME_RELATIONSHIPS.each do |r|
        r1 = r.valid_subject_ranks.collect { |i| i.to_s }
        r1 = ['string'] + r1
        r1 = r1.collect { |i| i.class.to_s }.uniq
        expect(r1.first).to eq('String')
        expect(r1.size).to eq(1)
      end
    end
  end

  context 'validation' do
    context 'required attributes' do
      before(:each) {
        taxon_name_relationship.valid?
      }
      specify 'subject_taxon_name' do
        expect(taxon_name_relationship.errors.include?(:subject_taxon_name)).to be_truthy
      end

      specify 'object_taxon_name' do
        expect(taxon_name_relationship.errors.include?(:object_taxon_name)).to be_truthy
      end

      specify 'type' do
        expect(taxon_name_relationship.errors.include?(:type)).to be_truthy
      end
    end

    specify 'object_taxon_name != subject_taxon_name' do
      taxon_name_relationship.object_taxon_name  = species
      taxon_name_relationship.subject_taxon_name = species
      taxon_name_relationship.valid?
      expect(taxon_name_relationship.errors.include?(:object_taxon_name_id)).to be_truthy
    end

    specify 'subject_taxon_name != Protonym' do
      taxon_name_relationship.type               = 'TaxonNameRelationship::Combination::Genus'
      c                                          = FactoryBot.build(:combination)
      taxon_name_relationship.object_taxon_name  = genus
      taxon_name_relationship.subject_taxon_name = c
      taxon_name_relationship.valid?
      expect(taxon_name_relationship.errors.include?(:subject_taxon_name_id)).to be_truthy
      expect(taxon_name_relationship.errors.include?(:object_taxon_name_id)).to be_truthy
    end


    context 'object and subject should share the same potentially_validating code' do
      specify 'same code' do
        r = FactoryBot.build_stubbed(:type_species_relationship)
        r.valid?
        expect(r.errors.include?(:object_taxon_name_id)).to be_falsey
      end

      specify 'different code' do
        r = FactoryBot.build_stubbed(:type_species_relationship, object_taxon_name: FactoryBot.build(:icn_genus))
        expect(r.valid?).to be_falsey
        expect(r.errors.include?(:object_taxon_name_id)).to be_truthy
      end

      specify 'valid object rank' do
        r = FactoryBot.build_stubbed(:type_species_relationship)
        expect(r.valid?).to be_truthy
        expect(r.errors.include?(:object_taxon_name_id)).to be_falsey
        expect(r.errors.include?(:subject_taxon_name_id)).to be_falsey
      end

      specify 'protonym should not have a combination relationships' do
        r = FactoryBot.build_stubbed(:type_species_relationship, subject_taxon_name: genus, object_taxon_name: species, type: 'TaxonNameRelationship::Combination::Genus')
        expect(r.valid?).to be_falsey
        expect(r.errors.include?(:type)).to be_truthy
      end

      specify 'subject and object share nomenclatural rank group' do
        r = FactoryBot.build_stubbed(:type_species_relationship, subject_taxon_name: species, object_taxon_name: genus, type: 'TaxonNameRelationship::Iczn::Invalidating::Synonym')
        expect(r.valid?).to be_falsey
        expect(r.errors.include?(:object_taxon_name_id)).to be_truthy
      end
    end

    context 'type' do
      specify 'is invalid when not a valid TaxonNameRelationship' do # "invalidly_published when not a TaxonNameRelationship" ?!
        taxon_name_relationship.type = 'foo'
        taxon_name_relationship.valid?
        expect(taxon_name_relationship.errors.include?(:type)).to be_truthy
        taxon_name_relationship.type = 'Specimen'
        taxon_name_relationship.valid?
        expect(taxon_name_relationship.errors.include?(:type)).to be_truthy
      end

      specify 'is valid when a defined TaxonNameRelationship' do
        taxon_name_relationship.type = 'TaxonNameRelationship::Combination::Genus'
        taxon_name_relationship.valid?
        expect(taxon_name_relationship.errors.include?(:typification)).to be_falsey
      end
    end

  end

  context 'after save' do
    context 'cached values are set' do

      let(:g1) { FactoryBot.create(:relationship_genus, name: 'Aus', parent: family) }
      let(:g2) { FactoryBot.create(:relationship_genus, name: 'Bus', parent: family) }
      let(:s1) { FactoryBot.create(:relationship_species, name: 'aus', parent: g1) }
      let(:s2) { FactoryBot.create(:relationship_species, name: 'bus', parent: g2) }

      specify 'for cached_primary_homony' do
        s1.original_genus = g2
        s1.save!
        expect(s1.cached_primary_homonym).to eq('Bus aus')
      end

      # OriginalCombination#set_cached_names_for_taxon_names refreshes
      # object_taxon_name via #reload rather than a separately-fetched
      # TaxonName instance, so the already-memoized association on the
      # relationship itself reflects the update - checked here through r,
      # not a freshly-fetched s1, to catch a regression back to a separate
      # instance the relationship's own association would never see.
      specify 'object_taxon_name association is refreshed in place, not left stale' do
        r = TaxonNameRelationship::OriginalCombination::OriginalGenus.create!(subject_taxon_name: g1, object_taxon_name: s1)
        # Reassigns the original genus itself (Aus -> Bus), which is what
        # set_cached_names_for_taxon_names's #reload+#update_cached_
        # original_combinations recompute on s1's cached_primary_homonym.
        r.update!(subject_taxon_name: g2)
        expect(r.object_taxon_name.cached_primary_homonym).to eq('Bus aus')
      end

      specify 'for cached_author' do
        s1.original_genus = g1
        s1.save!
        expect(s1.cached_author_year).to eq('McAtee, 1900')
        s1.original_genus = g2
        s1.save!
        expect(s1.cached_author_year).to eq('(McAtee, 1900)')
      end

      # The `|| destroyed?` in set_cached_names_for_taxon_names's guard exists
      # for a plain destroy performed through an instance that never itself
      # reassigned subject/object_taxon_name - e.g. destroying a
      # freshly-loaded copy of the relationship, as an ordinary "delete this
      # relationship" flow would. flag_taxon_name_reassignment's ivar is only
      # ever set to true by that instance's *own* before_save, so on a fresh
      # instance it's still nil/false; without `|| destroyed?`, the
      # after_commit would skip the cache update entirely. Using
      # TaxonNameRelationship.find (not r1.reload) is essential here - r1
      # itself already flagged the ivar true back when it was created, and
      # #reload never clears that, so destroying r1 directly would pass even
      # without the `destroyed?` guard.
      specify 'destroyed via a freshly-loaded instance that never reassigned itself' do
        r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(subject_taxon_name: g2, object_taxon_name: g1)
        g2.reload
        expect(g2.cached_valid_taxon_name_id).to eq(g1.id)

        TaxonNameRelationship.find(r1.id).destroy!

        g2.reload
        expect(g2.cached_valid_taxon_name_id).to eq(g2.id)
        expect(g2.cached_is_valid).to be_truthy
      end

      # set_cached_names_for_taxon_names's after_commit is deferred, so it
      # can run after subject_taxon_name was destroyed elsewhere in the same
      # unify chain. If subject_taxon_name was already memoized on r1 before
      # that happened, the belongs_to reader returns the stale,
      # no-longer-persisted instance rather than nil - reproduced here by
      # memoizing g2 on r1, destroying r1 itself (satisfying the FK on
      # taxon_name_relationships.subject_taxon_name_id) and then g2, and
      # invoking the callback again as the deferred after_commit would.
      # Mirrors the identical fix on
      # TaxonNameRelationship::OriginalCombination#set_cached_names_for_taxon_names.
      specify 'does not raise when subject_taxon_name is memoized but its row is gone by the time the callback runs' do
        r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(subject_taxon_name: g2, object_taxon_name: g1)
        # Without this, the belongs_to reader would just re-query and return
        # nil directly once g2 is gone below, short-circuiting at `return
        # true unless t` before ever reaching the #reload this test targets.
        r1.subject_taxon_name # memoize g2 on r1's association cache

        r1.destroy! # satisfies the FK, fires the callback once normally (g2 still exists here)
        g2.destroy! # g2's row is gone, but r1 still holds the stale memoized instance

        # t.reload (on the stale memoized g2) raises RecordNotFound here -
        # confirms it's rescued rather than propagating.
        expect { r1.send(:set_cached_names_for_taxon_names) }.not_to raise_error
      end

      # set_cached_names_for_taxon_names relies on
      # TaxonNameRelationship#flag_taxon_name_reassignment's ivar, not
      # _previously_changed?, to notice a reassignment - because #reload
      # resets ordinary AR dirty-tracking back to whatever's in the DB, but
      # leaves plain instance variables untouched. Reassign object_taxon_name,
      # then reload that very same r1 instance (as unify's own dedup path
      # does elsewhere in the same transaction) before letting the
      # transaction close: the deferred after_commit still has to pick up
      # the reassignment via the ivar, since _previously_changed? alone
      # would already read false by the time it runs.
      specify 'cached_valid_taxon_name_id updates after the reassigning instance is reloaded before commit' do
        g3 = FactoryBot.create(:relationship_genus, name: 'Cus', parent: family)
        r1 = TaxonNameRelationship::Iczn::Invalidating::Synonym.create!(subject_taxon_name: g2, object_taxon_name: g1)
        expect(g2.reload.cached_valid_taxon_name_id).to eq(g1.id)

        TaxonNameRelationship.transaction do
          # object_taxon_name_id_changed? on this save sets the ivar true.
          r1.update(object_taxon_name: g3)
          # Wipes AR's own dirty-tracking (_previously_changed?) back to
          # matching the just-saved row, but leaves the ivar untouched -
          # that's the gap flag_taxon_name_reassignment exists to cover.
          r1.reload
        end

        expect(g2.reload.cached_valid_taxon_name_id).to eq(g3.id)
      end

    end
  end

  context 'usage' do
    specify 'can be created through assignment by reference to named through relationship' do
      g                = FactoryBot.create(:relationship_genus)
      s                = FactoryBot.create(:relationship_species, parent: g)
      s.original_genus = g
      expect(s.save).to be_truthy
      s.reload
      expect(s.all_taxon_name_relationships.count).to be > 0
    end
  end

  context 'concerns' do
    it_behaves_like 'citations'
    it_behaves_like 'is_data'
  end

end
