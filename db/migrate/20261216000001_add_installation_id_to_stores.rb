class AddInstallationIdToStores < ActiveRecord::Migration[8.1]
  def change
    add_column :stores, :installation_id, :string
    add_index :stores, :installation_id, unique: true
  end
end
