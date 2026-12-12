class CreateImpersonations < ActiveRecord::Migration[8.1]
  def change
    create_table :impersonations do |t|
      t.references :operator, null: false, foreign_key: true
      t.references :tenant, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.string :reason, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.datetime :created_at, null: false
    end
    add_index :impersonations, :token_digest, unique: true

    # O log do cliente passa a registrar também ações de operadores (acesso assistido).
    change_column_null :audit_logs, :actor_id, true
    change_column_null :audit_logs, :team_id, true
    add_reference :audit_logs, :operator, foreign_key: true
  end
end
