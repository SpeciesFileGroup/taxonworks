# For Match::Source::Gather, which gathers candidate Sources by a trigram
# word-similarity (`<%`) of a citation's first surname against
# `cached_author_string`. Without the index that's a scan of every Source per
# citation: on ~295k Sources, gathering for 100 citations took 4.5s without
# it, 0.5s with it. The index is ~15MB there (src_cached_gin_trgm is ~96MB).
class AddGinTrgmIndexToSourcesCachedAuthorString < ActiveRecord::Migration[8.1]
  def change
    add_index :sources, :cached_author_string,
      using: :gin,
      opclass: :gin_trgm_ops,
      name: 'src_cached_author_string_gin_trgm'
  end
end
