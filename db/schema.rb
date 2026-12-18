# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_16_000002) do
  create_table "stores", force: :cascade do |t|
    t.bigint "jumpseller_store_id", null: false
    t.string "code"
    t.string "name"
    t.text "access_token"
    t.text "refresh_token"
    t.datetime "token_expires_at"
    t.string "scopes"
    t.text "hooks_token"
    t.datetime "installed_at"
    t.datetime "authorized_at"
    t.datetime "webhooks_sync_requested_at"
    t.datetime "uninstalled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "installation_id"
    t.datetime "token_refresh_started_at"
    t.index ["code"], name: "index_stores_on_code"
    t.index ["installation_id"], name: "index_stores_on_installation_id", unique: true
    t.index ["jumpseller_store_id"], name: "index_stores_on_jumpseller_store_id", unique: true
  end

  create_table "webhook_deliveries", force: :cascade do |t|
    t.integer "store_id", null: false
    t.string "delivery_id", null: false
    t.string "event", null: false
    t.json "payload"
    t.datetime "processed_at"
    t.datetime "failed_at"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_webhook_deliveries_on_created_at"
    t.index ["delivery_id"], name: "index_webhook_deliveries_on_delivery_id", unique: true
    t.index ["store_id"], name: "index_webhook_deliveries_on_store_id"
  end

  create_table "webhooks", force: :cascade do |t|
    t.integer "store_id", null: false
    t.string "event", null: false
    t.bigint "jumpseller_hook_id"
    t.text "token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["store_id", "event"], name: "index_webhooks_on_store_id_and_event", unique: true
    t.index ["store_id"], name: "index_webhooks_on_store_id"
  end

  add_foreign_key "webhook_deliveries", "stores"
  add_foreign_key "webhooks", "stores"
end
