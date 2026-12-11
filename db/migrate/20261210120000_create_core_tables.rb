class CreateCoreTables < ActiveRecord::Migration[8.1]
  def change
    create_table :tenants do |t|
      t.string :name, null: false
      t.string :slug, null: false, index: { unique: true }
      t.timestamps
    end

    create_table :teams do |t|
      t.references :tenant, null: false, foreign_key: true
      t.string :name, null: false
      t.decimal :monthly_budget_usd, precision: 12, scale: 6, null: false, default: 0
      t.integer :warn_threshold_pct, null: false, default: 80
      t.timestamps
    end

    create_table :users do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :team, null: false, foreign_key: true
      t.string :email, null: false
      t.string :name, null: false
      t.string :role, null: false, default: "member"
      t.string :api_token_digest, null: false, index: { unique: true }
      t.timestamps
    end
    add_index :users, [ :tenant_id, :email ], unique: true

    create_table :ai_requests do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :team, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :client, null: false, default: "api"
      t.string :task_type, null: false, default: "general"
      t.text :prompt_masked, null: false
      t.text :response
      t.string :model, null: false
      t.decimal :complexity, precision: 4, scale: 3, null: false
      t.integer :input_tokens, null: false, default: 0
      t.integer :output_tokens, null: false, default: 0
      t.decimal :cost_usd, precision: 12, scale: 6, null: false, default: 0
      t.string :status, null: false
      t.integer :pii_masked_count, null: false, default: 0
      t.integer :latency_ms, null: false, default: 0
      t.timestamps
    end
    add_index :ai_requests, [ :team_id, :status, :created_at ]

    create_table :audit_logs do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :actor, null: false, foreign_key: { to_table: :users }
      t.references :team, null: false, foreign_key: true
      t.references :ai_request, foreign_key: true
      t.string :action, null: false
      t.string :model
      t.decimal :cost_usd, precision: 12, scale: 6, null: false, default: 0
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
    end
    add_index :audit_logs, [ :tenant_id, :occurred_at ]
    add_index :audit_logs, [ :team_id, :action, :occurred_at ]
  end
end
