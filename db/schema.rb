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

ActiveRecord::Schema[8.1].define(version: 2026_12_23_081513) do
  create_table "accounts", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "iban"
    t.text "description"
    t.bigint "user_id"
    t.string "kind", default: "bank", null: false
    t.boolean "allow_negative", default: false, null: false
    t.decimal "opening_balance", precision: 12, scale: 2, default: "0.0", null: false
    t.date "opening_date", default: "2027-01-01", null: false
    t.index ["name"], name: "index_accounts_on_name", unique: true
    t.index ["user_id"], name: "index_accounts_on_user_id"
  end

  create_table "api_tokens", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "scopes"
    t.datetime "expires_at"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "movements", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.bigint "from_account_id"
    t.bigint "to_account_id"
    t.bigint "type_id"
    t.bigint "user_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.date "date", null: false
    t.integer "year", null: false
    t.integer "month", null: false
    t.integer "day", null: false
    t.text "note"
    t.text "raw_note"
    t.bigint "source_movement_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["date"], name: "index_movements_on_date"
    t.index ["from_account_id"], name: "index_movements_on_from_account_id"
    t.index ["month"], name: "index_movements_on_month"
    t.index ["source_movement_id", "date"], name: "index_movements_on_source_movement_id_and_date", unique: true
    t.index ["to_account_id"], name: "index_movements_on_to_account_id"
    t.index ["type_id"], name: "index_movements_on_type_id"
    t.index ["user_id"], name: "index_movements_on_user_id"
    t.index ["year"], name: "index_movements_on_year"
  end

  create_table "operation_withdrawals", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.bigint "operation_id", null: false
    t.bigint "withdrawal_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["operation_id", "withdrawal_id"], name: "index_operation_withdrawals_on_operation_id_and_withdrawal_id", unique: true
    t.index ["withdrawal_id"], name: "fk_rails_abbe90ea9e"
  end

  create_table "operations", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.text "note"
    t.string "sign", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.bigint "type_id", null: false
    t.bigint "user_id", null: false
    t.date "date", null: false
    t.integer "year", null: false
    t.integer "month", null: false
    t.integer "day", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.text "raw_note"
    t.bigint "account_id"
    t.bigint "source_operation_id"
    t.index ["account_id"], name: "index_operations_on_account_id"
    t.index ["day"], name: "index_operations_on_day"
    t.index ["month"], name: "index_operations_on_month"
    t.index ["sign"], name: "index_operations_on_sign", length: 191
    t.index ["source_operation_id", "date"], name: "index_operations_on_source_operation_id_and_date", unique: true
    t.index ["source_operation_id"], name: "index_operations_on_source_operation_id"
    t.index ["type_id"], name: "index_operations_on_type_id"
    t.index ["user_id"], name: "index_operations_on_user_id"
    t.index ["year"], name: "index_operations_on_year"
  end

  create_table "recurrence_rules", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.bigint "operation_id", null: false
    t.text "rule", size: :long, null: false, collation: "utf8mb4_bin"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["operation_id"], name: "index_recurrence_rules_on_operation_id", unique: true
    t.check_constraint "json_valid(`rule`)", name: "rule"
  end

  create_table "solid_cable_messages", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.binary "channel", limit: 1024, null: false
    t.binary "payload", size: :long, null: false
    t.datetime "created_at", null: false
    t.bigint "channel_hash", null: false
    t.index ["channel"], name: "index_solid_cable_messages_on_channel"
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_entries", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.binary "key", limit: 1024, null: false
    t.binary "value", size: :long, null: false
    t.datetime "created_at", null: false
    t.bigint "key_hash", null: false
    t.integer "byte_size", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "transfers", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.bigint "from_account_id"
    t.bigint "to_account_id"
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.date "date", null: false
    t.integer "year", null: false
    t.integer "month", null: false
    t.integer "day", null: false
    t.bigint "user_id", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["date"], name: "index_transfers_on_date"
    t.index ["from_account_id"], name: "index_transfers_on_from_account_id"
    t.index ["month"], name: "index_transfers_on_month"
    t.index ["to_account_id"], name: "index_transfers_on_to_account_id"
    t.index ["user_id"], name: "index_transfers_on_user_id"
    t.index ["year"], name: "index_transfers_on_year"
  end

  create_table "types", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "description"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "master_type_id"
    t.decimal "spending_roof", precision: 12, scale: 2
    t.text "spending_limit", size: :long, collation: "utf8mb4_bin"
    t.boolean "disabled", default: false, null: false
    t.boolean "income", default: false, null: false
    t.index ["disabled"], name: "index_types_on_disabled"
    t.index ["income"], name: "index_types_on_income"
    t.index ["name"], name: "index_types_on_name", length: 191
  end

  create_table "users", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.boolean "blocked", default: false, null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["email"], name: "index_users_on_email", length: 191
    t.index ["name"], name: "index_users_on_name", length: 191
  end

  create_table "withdrawals", charset: "utf8mb4", collation: "utf8mb4_general_ci", force: :cascade do |t|
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.date "date", null: false
    t.text "note"
    t.integer "year", null: false
    t.integer "month", null: false
    t.integer "day", null: false
    t.integer "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "complete", default: false
    t.boolean "archive", default: false
    t.boolean "auto", default: false, null: false
    t.bigint "account_id"
    t.index ["account_id"], name: "index_withdrawals_on_account_id"
    t.index ["day"], name: "index_withdrawals_on_day"
    t.index ["month"], name: "index_withdrawals_on_month"
    t.index ["user_id"], name: "index_withdrawals_on_user_id"
    t.index ["year"], name: "index_withdrawals_on_year"
  end

  add_foreign_key "accounts", "users"
  add_foreign_key "api_tokens", "users", on_delete: :cascade
  add_foreign_key "movements", "accounts", column: "from_account_id"
  add_foreign_key "movements", "accounts", column: "to_account_id"
  add_foreign_key "movements", "types"
  add_foreign_key "movements", "users"
  add_foreign_key "operation_withdrawals", "operations", on_delete: :cascade
  add_foreign_key "operation_withdrawals", "withdrawals", on_delete: :cascade
  add_foreign_key "operations", "accounts"
  add_foreign_key "operations", "types"
  add_foreign_key "operations", "users"
  add_foreign_key "recurrence_rules", "movements", column: "operation_id"
  add_foreign_key "transfers", "accounts", column: "from_account_id"
  add_foreign_key "transfers", "accounts", column: "to_account_id"
  add_foreign_key "transfers", "users"
  add_foreign_key "withdrawals", "accounts", on_delete: :nullify
end
