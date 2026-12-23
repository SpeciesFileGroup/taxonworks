# CollectionObjectObservation and DerivedCollectionObject are unused.
# Breaking, data is not migrated.
class DropCollectionObjectObservations < ActiveRecord::Migration[8.1]
  def change
    drop_table :derived_collection_objects
    drop_table :collection_object_observations
  end
end
