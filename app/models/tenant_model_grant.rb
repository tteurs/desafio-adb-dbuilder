# Concessão de um modelo a um tenant pela plataforma: é o "plano" (SDD §14.2).
class TenantModelGrant < ApplicationRecord
  belongs_to :tenant
  belongs_to :llm_model

  validates :llm_model_id, uniqueness: { scope: :tenant_id }
end
