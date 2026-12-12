class CreateModelPolicies < ActiveRecord::Migration[8.1]
  def change
    create_table :model_policies do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :llm_model, null: false, foreign_key: true
      t.references :team, foreign_key: true
      t.references :user, foreign_key: true
      t.string :effect, null: false
      t.timestamps
    end
    add_index :model_policies, %i[llm_model_id team_id], unique: true, where: "team_id IS NOT NULL", name: "index_model_policies_unique_team"
    add_index :model_policies, %i[llm_model_id user_id], unique: true, where: "user_id IS NOT NULL", name: "index_model_policies_unique_user"
    add_check_constraint :model_policies, "(team_id IS NULL) <> (user_id IS NULL)", name: "model_policies_one_scope"
    add_check_constraint :model_policies, "effect IN ('allow', 'deny')", name: "model_policies_effect"
  end
end
