class CreateOperators < ActiveRecord::Migration[8.1]
  def change
    create_table :operators do |t|
      t.string :name, null: false
      t.string :email, null: false
      t.string :role, null: false, default: "support"
      t.string :api_key_digest, null: false
      t.text :otp_secret, null: false
      t.bigint :last_otp_step
      t.datetime :disabled_at
      t.timestamps
    end
    add_index :operators, :email, unique: true
    add_index :operators, :api_key_digest, unique: true

    create_table :operator_sessions do |t|
      t.references :operator, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.datetime :created_at, null: false
    end
    add_index :operator_sessions, :token_digest, unique: true

    create_table :platform_audit_logs do |t|
      t.references :operator, foreign_key: true
      t.string :action, null: false
      t.string :target_type
      t.bigint :target_id
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
    end
    add_index :platform_audit_logs, :occurred_at

    add_foreign_key :eval_runs, :operators
  end
end
