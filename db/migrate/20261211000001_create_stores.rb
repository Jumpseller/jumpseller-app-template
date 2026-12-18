class CreateStores < ActiveRecord::Migration[8.1]
  def change
    create_table :stores do |t|
      t.bigint :jumpseller_store_id, null: false
      t.string :code
      t.string :name
      t.text :access_token
      t.text :refresh_token
      t.datetime :token_expires_at
      t.string :scopes
      t.text :hooks_token
      t.datetime :installed_at
      t.datetime :authorized_at
      t.datetime :webhooks_sync_requested_at
      t.datetime :uninstalled_at
      t.timestamps
    end
    add_index :stores, :jumpseller_store_id, unique: true
    add_index :stores, :code
  end
end
