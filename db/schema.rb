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

ActiveRecord::Schema[7.2].define(version: 2026_12_03_090000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_stat_statements"
  enable_extension "pgcrypto"
  enable_extension "plpgsql"

  create_table "api_keys", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "created_by_id", null: false
    t.string "name", null: false
    t.string "kind", default: "service", null: false
    t.string "token_digest", null: false
    t.string "token_prefix", null: false
    t.string "scopes", default: [], null: false, array: true
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "last_used_at"
    t.inet "last_used_ip"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_api_keys_on_created_by_id"
    t.index ["token_digest"], name: "index_api_keys_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_keys_on_user_id"
  end

  create_table "billing_periods", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.date "period_start", null: false
    t.date "period_end", null: false
    t.integer "status", default: 0, null: false
    t.integer "invoices_created", default: 0, null: false
    t.integer "invoices_skipped", default: 0, null: false
    t.integer "exempt_skipped", default: 0, null: false
    t.jsonb "errors_log", default: [], null: false
    t.uuid "executed_by_id"
    t.datetime "executed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["executed_by_id"], name: "index_billing_periods_on_executed_by_id"
    t.index ["period_start"], name: "index_billing_periods_on_period_start", unique: true
    t.index ["status"], name: "index_billing_periods_on_status"
  end

  create_table "invoice_line_items", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "invoice_id", null: false
    t.uuid "reservation_id"
    t.string "description", null: false
    t.integer "quantity", default: 1, null: false
    t.decimal "unit_price", precision: 10, scale: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invoice_id"], name: "index_invoice_line_items_on_invoice_id"
    t.index ["reservation_id"], name: "index_invoice_line_items_on_reservation_id"
  end

  create_table "invoices", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.integer "cashctrl_invoice_id"
    t.integer "cashctrl_person_id", null: false
    t.date "period_start", null: false
    t.date "period_end", null: false
    t.decimal "total_amount", precision: 10, scale: 2, default: "0.0", null: false
    t.integer "status", default: 0, null: false
    t.string "cashctrl_status"
    t.datetime "sent_at"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cashctrl_invoice_id"], name: "index_invoices_on_cashctrl_invoice_id"
    t.index ["status"], name: "index_invoices_on_status"
    t.index ["user_id", "period_start"], name: "index_invoices_on_user_id_and_period_start", unique: true
    t.index ["user_id"], name: "index_invoices_on_user_id"
  end

  create_table "parking_spots", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.integer "number", null: false
    t.boolean "charger_available", default: false, null: false
    t.boolean "unavailable", default: false, null: false
    t.string "unavailability_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "allowed_vehicle_type", default: 0, null: false
    t.boolean "archived", default: false, null: false
    t.index ["number"], name: "index_parking_spots_on_number", unique: true
  end

  create_table "reservations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "parking_spot_id", null: false
    t.uuid "vehicle_id"
    t.uuid "user_id"
    t.boolean "cancelled", default: false, null: false
    t.date "date", null: false
    t.datetime "start_time", null: false
    t.datetime "end_time", null: false
    t.boolean "half_day", default: false, null: false
    t.boolean "am", default: false, null: false
    t.datetime "cancelled_at"
    t.string "cancelled_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.float "price"
    t.string "type"
    t.string "guest_name"
    t.string "guest_license_plate"
    t.uuid "created_by_id"
    t.index ["created_by_id"], name: "index_reservations_on_created_by_id"
    t.index ["parking_spot_id"], name: "index_reservations_on_parking_spot_id"
    t.index ["type"], name: "index_reservations_on_type"
    t.index ["user_id"], name: "index_reservations_on_user_id"
    t.index ["vehicle_id"], name: "index_reservations_on_vehicle_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "email", null: false
    t.string "username", null: false
    t.integer "role"
    t.string "encrypted_password"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.inet "current_sign_in_ip"
    t.inet "last_sign_in_ip"
    t.boolean "disabled", default: false, null: false
    t.string "first_name"
    t.string "last_name"
    t.string "preferred_language", default: "de", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "provider"
    t.string "uid"
    t.integer "billing_type", default: 0, null: false
    t.integer "cashctrl_person_id"
    t.integer "cashctrl_private_account_id"
    t.decimal "prepaid_threshold", precision: 10, scale: 2
    t.decimal "prepaid_topup_amount", precision: 10, scale: 2
    t.string "address_line1"
    t.string "address_line2"
    t.string "postal_code"
    t.string "city"
    t.string "country_code", default: "CH"
    t.string "terms_version"
    t.datetime "terms_accepted_at"
    t.index ["billing_type"], name: "index_users_on_billing_type"
    t.index ["cashctrl_person_id"], name: "index_users_on_cashctrl_person_id"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["provider"], name: "index_users_on_provider"
    t.index ["uid"], name: "index_users_on_uid"
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  create_table "vehicles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.boolean "ev", default: false, null: false
    t.string "license_plate_number", null: false
    t.string "make", null: false
    t.string "model", null: false
    t.integer "vehicle_type", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["license_plate_number"], name: "index_vehicles_on_license_plate_number", unique: true
    t.index ["user_id"], name: "index_vehicles_on_user_id"
  end

  add_foreign_key "api_keys", "users"
  add_foreign_key "api_keys", "users", column: "created_by_id"
  add_foreign_key "billing_periods", "users", column: "executed_by_id"
  add_foreign_key "invoice_line_items", "invoices"
  add_foreign_key "invoice_line_items", "reservations"
  add_foreign_key "invoices", "users"
  add_foreign_key "reservations", "parking_spots"
  add_foreign_key "reservations", "users"
  add_foreign_key "reservations", "users", column: "created_by_id"
  add_foreign_key "reservations", "vehicles"
  add_foreign_key "vehicles", "users"
end
