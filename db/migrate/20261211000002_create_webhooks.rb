class CreateWebhooks < ActiveRecord::Migration[8.1]
  def change
    create_table :webhooks do |t|
      t.references :store, null: false, foreign_key: true
      t.string :event, null: false
      t.bigint :jumpseller_hook_id
      t.text :token, null: false
      t.timestamps
    end
    add_index :webhooks, [ :store_id, :event ], unique: true

    create_table :webhook_deliveries do |t|
      t.references :store, null: false, foreign_key: true
      t.string :delivery_id, null: false
      t.string :event, null: false
      t.json :payload
      t.datetime :processed_at
      t.datetime :failed_at
      t.text :error
      t.timestamps
    end
    add_index :webhook_deliveries, :delivery_id, unique: true
    add_index :webhook_deliveries, :created_at
  end
end
