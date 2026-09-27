class AddIndexToActiveStorageBlobsChecksum < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Supports Image lookup by sha (hex MD5 -> base64 checksum), see Image.with_sha
  def change
    add_index :active_storage_blobs, :checksum, algorithm: :concurrently
  end
end
