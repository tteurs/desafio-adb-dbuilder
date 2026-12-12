# Restrição do admin do tenant sobre um modelo concedido, por equipe OU usuário (SDD §14.3).
# O cliente restringe, nunca amplia: o modelo precisa estar concedido ao tenant.
class ModelPolicy < ApplicationRecord
  EFFECTS = %w[allow deny].freeze

  belongs_to :tenant
  belongs_to :llm_model
  belongs_to :team, optional: true
  belongs_to :user, optional: true

  validates :effect, inclusion: { in: EFFECTS }
  validate :exactly_one_scope
  validate :scope_in_same_tenant
  validate :model_granted_to_tenant
  validates :team_id, uniqueness: { scope: :llm_model_id }, allow_nil: true
  validates :user_id, uniqueness: { scope: :llm_model_id }, allow_nil: true

  def scope_type = team_id ? "team" : "user"

  def as_api_json
    { id:, llm_model_id:, model: llm_model.key, scope: scope_type, team_id:, user_id:, effect: }
  end

  private

  def exactly_one_scope
    errors.add(:base, "informe equipe OU usuário") if team_id.nil? == user_id.nil?
  end

  def scope_in_same_tenant
    errors.add(:team, "deve ser do mesmo tenant") if team && team.tenant_id != tenant_id
    errors.add(:user, "deve ser do mesmo tenant") if user && user.tenant_id != tenant_id
  end

  def model_granted_to_tenant
    return if llm_model.nil? || tenant.nil?
    return if TenantModelGrant.exists?(tenant_id:, llm_model_id:)
    errors.add(:llm_model, "não está no plano da empresa")
  end
end
