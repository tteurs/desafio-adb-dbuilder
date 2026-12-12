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

ActiveRecord::Schema[8.1].define(version: 2026_12_11_120500) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "ai_requests", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "team_id", null: false
    t.bigint "user_id", null: false
    t.string "client", default: "api", null: false
    t.string "task_type", default: "general", null: false
    t.text "prompt_masked", null: false
    t.text "response"
    t.string "model", null: false
    t.decimal "complexity", precision: 4, scale: 3, null: false
    t.integer "input_tokens", default: 0, null: false
    t.integer "output_tokens", default: 0, null: false
    t.decimal "cost_usd", precision: 12, scale: 6, default: "0.0", null: false
    t.string "status", null: false
    t.integer "pii_masked_count", default: 0, null: false
    t.integer "latency_ms", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "status", "created_at"], name: "index_ai_requests_on_team_id_and_status_and_created_at"
    t.index ["team_id"], name: "index_ai_requests_on_team_id"
    t.index ["tenant_id"], name: "index_ai_requests_on_tenant_id"
    t.index ["user_id"], name: "index_ai_requests_on_user_id"
  end

  create_table "audit_logs", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "actor_id"
    t.bigint "team_id"
    t.bigint "ai_request_id"
    t.string "action", null: false
    t.string "model"
    t.decimal "cost_usd", precision: 12, scale: 6, default: "0.0", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.bigint "operator_id"
    t.index ["actor_id"], name: "index_audit_logs_on_actor_id"
    t.index ["ai_request_id"], name: "index_audit_logs_on_ai_request_id"
    t.index ["operator_id"], name: "index_audit_logs_on_operator_id"
    t.index ["team_id", "action", "occurred_at"], name: "index_audit_logs_on_team_id_and_action_and_occurred_at"
    t.index ["team_id"], name: "index_audit_logs_on_team_id"
    t.index ["tenant_id", "occurred_at"], name: "index_audit_logs_on_tenant_id_and_occurred_at"
    t.index ["tenant_id"], name: "index_audit_logs_on_tenant_id"
  end

  create_table "eval_runs", force: :cascade do |t|
    t.bigint "llm_model_id", null: false
    t.bigint "operator_id"
    t.decimal "score", precision: 5, scale: 4, null: false
    t.decimal "min_score", precision: 5, scale: 4, null: false
    t.boolean "passed", null: false
    t.string "fingerprint", null: false
    t.jsonb "results", default: [], null: false
    t.datetime "created_at", null: false
    t.index ["llm_model_id", "created_at"], name: "index_eval_runs_on_llm_model_id_and_created_at"
    t.index ["llm_model_id"], name: "index_eval_runs_on_llm_model_id"
  end

  create_table "impersonations", force: :cascade do |t|
    t.bigint "operator_id", null: false
    t.bigint "tenant_id", null: false
    t.string "token_digest", null: false
    t.string "reason", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.index ["operator_id"], name: "index_impersonations_on_operator_id"
    t.index ["tenant_id"], name: "index_impersonations_on_tenant_id"
    t.index ["token_digest"], name: "index_impersonations_on_token_digest", unique: true
  end

  create_table "llm_models", force: :cascade do |t|
    t.string "key", null: false
    t.string "display_name", null: false
    t.string "provider", default: "orbita", null: false
    t.string "version", default: "1", null: false
    t.string "adapter", null: false
    t.string "tier", null: false
    t.decimal "price_in_per_1k", precision: 10, scale: 6, null: false
    t.decimal "price_out_per_1k", precision: 10, scale: 6, null: false
    t.integer "context_window", default: 8000, null: false
    t.string "data_region", default: "br", null: false
    t.string "status", default: "testing", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_llm_models_on_key", unique: true
    t.index ["tier", "status"], name: "index_llm_models_on_tier_and_status"
  end

  create_table "model_policies", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "llm_model_id", null: false
    t.bigint "team_id"
    t.bigint "user_id"
    t.string "effect", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["llm_model_id", "team_id"], name: "index_model_policies_unique_team", unique: true, where: "(team_id IS NOT NULL)"
    t.index ["llm_model_id", "user_id"], name: "index_model_policies_unique_user", unique: true, where: "(user_id IS NOT NULL)"
    t.index ["llm_model_id"], name: "index_model_policies_on_llm_model_id"
    t.index ["team_id"], name: "index_model_policies_on_team_id"
    t.index ["tenant_id"], name: "index_model_policies_on_tenant_id"
    t.index ["user_id"], name: "index_model_policies_on_user_id"
    t.check_constraint "(team_id IS NULL) <> (user_id IS NULL)", name: "model_policies_one_scope"
    t.check_constraint "effect::text = ANY (ARRAY['allow'::character varying, 'deny'::character varying]::text[])", name: "model_policies_effect"
  end

  create_table "operator_sessions", force: :cascade do |t|
    t.bigint "operator_id", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.index ["operator_id"], name: "index_operator_sessions_on_operator_id"
    t.index ["token_digest"], name: "index_operator_sessions_on_token_digest", unique: true
  end

  create_table "operators", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "role", default: "support", null: false
    t.string "api_key_digest", null: false
    t.text "otp_secret", null: false
    t.bigint "last_otp_step"
    t.datetime "disabled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["api_key_digest"], name: "index_operators_on_api_key_digest", unique: true
    t.index ["email"], name: "index_operators_on_email", unique: true
  end

  create_table "platform_audit_logs", force: :cascade do |t|
    t.bigint "operator_id"
    t.string "action", null: false
    t.string "target_type"
    t.bigint "target_id"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.index ["occurred_at"], name: "index_platform_audit_logs_on_occurred_at"
    t.index ["operator_id"], name: "index_platform_audit_logs_on_operator_id"
  end

  create_table "teams", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.string "name", null: false
    t.decimal "monthly_budget_usd", precision: 12, scale: 6, default: "0.0", null: false
    t.integer "warn_threshold_pct", default: 80, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["tenant_id"], name: "index_teams_on_tenant_id"
  end

  create_table "tenant_model_grants", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "llm_model_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["llm_model_id"], name: "index_tenant_model_grants_on_llm_model_id"
    t.index ["tenant_id", "llm_model_id"], name: "index_tenant_model_grants_on_tenant_id_and_llm_model_id", unique: true
    t.index ["tenant_id"], name: "index_tenant_model_grants_on_tenant_id"
  end

  create_table "tenants", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_tenants_on_slug", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "team_id", null: false
    t.string "email", null: false
    t.string "name", null: false
    t.string "role", default: "member", null: false
    t.string "api_token_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "disabled_at"
    t.index ["api_token_digest"], name: "index_users_on_api_token_digest", unique: true
    t.index ["team_id"], name: "index_users_on_team_id"
    t.index ["tenant_id", "email"], name: "index_users_on_tenant_id_and_email", unique: true
    t.index ["tenant_id"], name: "index_users_on_tenant_id"
  end

  add_foreign_key "ai_requests", "teams"
  add_foreign_key "ai_requests", "tenants"
  add_foreign_key "ai_requests", "users"
  add_foreign_key "audit_logs", "ai_requests"
  add_foreign_key "audit_logs", "operators"
  add_foreign_key "audit_logs", "teams"
  add_foreign_key "audit_logs", "tenants"
  add_foreign_key "audit_logs", "users", column: "actor_id"
  add_foreign_key "eval_runs", "llm_models"
  add_foreign_key "eval_runs", "operators"
  add_foreign_key "impersonations", "operators"
  add_foreign_key "impersonations", "tenants"
  add_foreign_key "model_policies", "llm_models"
  add_foreign_key "model_policies", "teams"
  add_foreign_key "model_policies", "tenants"
  add_foreign_key "model_policies", "users"
  add_foreign_key "operator_sessions", "operators"
  add_foreign_key "platform_audit_logs", "operators"
  add_foreign_key "teams", "tenants"
  add_foreign_key "tenant_model_grants", "llm_models"
  add_foreign_key "tenant_model_grants", "tenants"
  add_foreign_key "users", "teams"
  add_foreign_key "users", "tenants"
end
