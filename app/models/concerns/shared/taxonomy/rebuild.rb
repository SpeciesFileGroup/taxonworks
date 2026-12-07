# Rebuild all cached values for a set of TaxonNames (#5213).
#
# Names are rebuilt in dependency order: Protonyms from the root down
# (ancestors before descendants), then Combinations. Each name is rebuilt with
# its own #set_cached, without cascading (every impacted name is in the set).
#
# Some values are built from the cached values of other names (e.g. the valid
# name's cached_valid_taxon_name_id), so passes repeat until no value changes
# (a fixed point), up to MAX_PASSES.
#
# Names are processed in slices (D14), so memory is bounded by the slice size
# plus the id list. Each slice is loaded into a Shared::Taxonomy::Store.
#
# Only changed values are written (see TaxonName#deferring_cached_writes),
# through a Shared::Taxonomy::BulkUpdate flushed at the end of each slice.
# Database reads of other names in the same slice may therefore see their
# previous values; the fixed point (a pass with no changes) makes this exact.
#
# !! Values memoized in a store (e.g. Protonym#lowest_rank_coordinated_taxon)
# !! may be stale within a pass in which their inputs change, a following
# !! pass recomputes them. A pass with no changes is computed from stable
# !! inputs, so the fixed point is exact.
#
# Claude authored the majority of this class (#5213).
#
class Shared::Taxonomy::Rebuild

  MAX_PASSES = 4

  SLICE_SIZE = 500

  # @return [Array] of Hashes, per pass {names:, changed:}
  attr_reader :passes

  # @param taxon_name_ids [Enumerable]
  def initialize(taxon_name_ids)
    @ids = taxon_name_ids.to_a
    @passes = []
  end

  # @return [Hash] {names: Integer, passes: Integer, changed: Integer}
  def run
    ordered = ordered_ids
    columns = cached_columns

    MAX_PASSES.times do
      changed = 0

      ordered.each_slice(SLICE_SIZE) do |slice|
        names = ::TaxonName.where(id: slice).index_by(&:id)

        # Names in a slice are written through these instances, and the
        # store returns them wherever they are reached, so reads see writes.
        store = Shared::Taxonomy::Store.new(names.values)
        genders = gender_instances(slice)
        bulk_update = Shared::Taxonomy::BulkUpdate.new

        begin
          slice.each do |id|
            n = names[id]
            next if n.nil?

            before = n.attributes.slice(*columns)
            n.taxonomy_bulk_update = bulk_update
            rebuild(n, genders[id])
            changed += 1 if n.attributes.slice(*columns) != before
          ensure
            n&.taxonomy_bulk_update = nil
          end
        ensure
          bulk_update.flush
          store.release
        end
      end

      @passes << { names: ordered.size, changed: }
      break if changed == 0
    end

    { names: ordered.size, passes: @passes.size, changed: @passes.sum { |p| p[:changed] } }
  end

  private

  def cached_columns
    ::TaxonName.column_names.select { |c| c.start_with?('cached') }
  end

  # Protonyms ordered by depth, then id; Combinations last
  def ordered_ids
    depth = {}
    @ids.each_slice(10_000) do |s|
      depth.merge!(::TaxonNameHierarchy.where(descendant_id: s).group(:descendant_id).maximum(:generations))
    end

    types = {}
    @ids.each_slice(10_000) do |s|
      types.merge!(::TaxonName.where(id: s).pluck(:id, :type).to_h)
    end

    types.keys.sort_by { |id| [types[id] == 'Combination' ? 1 : 0, depth[id] || 0, id] }
  end

  # @return [Hash] {taxon_name_id => TaxonNameClassification}
  #   as TaxonName#gender_instance, the first (lowest id) gender classification
  def gender_instances(ids)
    ::TaxonNameClassification
      .where(taxon_name_id: ids)
      .with_type_base('TaxonNameClassification::Latinized::Gender')
      .order(:id)
      .reverse_each
      .index_by(&:taxon_name_id)
  end

  def rebuild(taxon_name, gender_instance)
    taxon_name.taxonomy_rebuilding = true
    set_cached_gender(taxon_name, gender_instance) if taxon_name.is_a?(::Protonym)
    taxon_name.send(:set_cached)
  ensure
    taxon_name.taxonomy_rebuilding = false
  end

  # Equivalent of TaxonNameClassification::Latinized::Gender#set_cached for the name itself
  def set_cached_gender(taxon_name, g)
    v = g.nil? ? nil : g.classification_label.downcase
    taxon_name.update_columns(cached_gender: v) if taxon_name.cached_gender != v
  end
end
