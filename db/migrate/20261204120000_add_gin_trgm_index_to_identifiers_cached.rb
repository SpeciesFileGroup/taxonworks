# For partial matching in the Matching identifiers filter facet
# (`match_identifiers_partial`), which compares `cached` with `ILIKE '%value%'`.
# Without the index that's a scan of every identifier in the project: on a
# project with ~800k identifiers, 100 partial values took ~17s without it,
# ~2s with it.
#
# UUIDs are left out (partial matching skips them, see
# `Queries::Concerns::Identifiers::MATCH_IDENTIFIERS_PARTIAL_EXCLUDED_TYPES`):
# they're over half of all identifiers, random 36 character strings (the
# worst case for a trigram index), and are what DwC indexing creates in bulk.
# Measured on ~9.7M identifiers (~5.2M of them UUIDs):
#
#                                    all identifiers   without UUIDs
#   size                             577MB             175MB
#   build time                       ~2.5 min          ~53s
#   100 partial values, ~1M project  ~4-6s             ~4.4s
#   10k single-row inserts           ~3.1s             ~2.5s   (~2.1s with no index)
#
# Built concurrently so writes to identifiers aren't blocked meanwhile.
class AddGinTrgmIndexToIdentifiersCached < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :identifiers, :cached,
      using: :gin,
      opclass: :gin_trgm_ops,
      name: 'identifiers_cached_gin_trgm',
      where: "type NOT LIKE 'Identifier::Global::Uuid%'",
      algorithm: :concurrently
  end
end
