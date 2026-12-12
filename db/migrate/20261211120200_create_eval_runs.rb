class CreateEvalRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :eval_runs do |t|
      t.references :llm_model, null: false, foreign_key: true
      t.bigint :operator_id
      t.decimal :score, precision: 5, scale: 4, null: false
      t.decimal :min_score, precision: 5, scale: 4, null: false
      t.boolean :passed, null: false
      t.string :fingerprint, null: false
      t.jsonb :results, null: false, default: []
      t.datetime :created_at, null: false
    end
    add_index :eval_runs, %i[llm_model_id created_at]
  end
end
