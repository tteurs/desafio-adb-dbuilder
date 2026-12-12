class CreateLlmCatalog < ActiveRecord::Migration[8.1]
  def change
    create_table :llm_models do |t|
      t.string :key, null: false
      t.string :display_name, null: false
      t.string :provider, null: false, default: "orbita"
      t.string :version, null: false, default: "1"
      t.string :adapter, null: false
      t.string :tier, null: false
      t.decimal :price_in_per_1k, precision: 10, scale: 6, null: false
      t.decimal :price_out_per_1k, precision: 10, scale: 6, null: false
      t.integer :context_window, null: false, default: 8000
      t.string :data_region, null: false, default: "br"
      t.string :status, null: false, default: "testing"
      t.timestamps
    end
    add_index :llm_models, :key, unique: true
    add_index :llm_models, %i[tier status]

    create_table :tenant_model_grants do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :llm_model, null: false, foreign_key: true
      t.timestamps
    end
    add_index :tenant_model_grants, %i[tenant_id llm_model_id], unique: true

    # Bancos já existentes continuam funcionando: cria os dois modelos de sempre e os concede a todos os tenants.
    reversible do |dir|
      dir.up do
        now = Time.current
        execute <<~SQL
          INSERT INTO llm_models (key, display_name, adapter, tier, price_in_per_1k, price_out_per_1k, status, created_at, updated_at)
          VALUES ('orbita-lite', 'Órbita Lite', 'orbita_lite', 'lite', 0.0005, 0.0015, 'active', #{quote(now)}, #{quote(now)}),
                 ('orbita-pro',  'Órbita Pro',  'orbita_pro',  'pro',  0.0100, 0.0300, 'active', #{quote(now)}, #{quote(now)})
        SQL
        execute <<~SQL
          INSERT INTO tenant_model_grants (tenant_id, llm_model_id, created_at, updated_at)
          SELECT t.id, m.id, #{quote(now)}, #{quote(now)} FROM tenants t CROSS JOIN llm_models m
        SQL
      end
    end
  end
end
