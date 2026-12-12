# Modelos de fábrica do catálogo: usados pelo seed, pela migração e pelos testes.
module LlmCatalog
  DEFAULTS = [
    { key: "orbita-lite", display_name: "Órbita Lite", adapter: "orbita_lite", tier: "lite",
      price_in_per_1k: "0.0005", price_out_per_1k: "0.0015", status: "active" },
    { key: "orbita-pro", display_name: "Órbita Pro", adapter: "orbita_pro", tier: "pro",
      price_in_per_1k: "0.0100", price_out_per_1k: "0.0300", status: "active" }
  ].freeze

  def self.ensure_defaults!
    DEFAULTS.map { |attrs| LlmModel.find_or_create_by!(key: attrs[:key]) { |m| m.assign_attributes(attrs) } }
  end

  def self.grant_active!(tenant)
    LlmModel.where(status: "active").find_each { |m| TenantModelGrant.find_or_create_by!(tenant:, llm_model: m) }
  end
end
