# Trilha de auditoria append-only: só metadados, nunca conteúdo de prompt/resposta.
class AuditLog < ApplicationRecord
  ACTIONS = %w[
    request.completed request.blocked budget.warning
    admin.team.created admin.team.updated admin.user.created admin.user.updated admin.user.token_rotated
    admin.policy.created admin.policy.deleted
    platform.impersonation.started platform.impersonation.revoked
  ].freeze

  belongs_to :tenant
  belongs_to :team, optional: true
  belongs_to :actor, class_name: "User", optional: true
  belongs_to :operator, optional: true
  belongs_to :ai_request, optional: true

  validates :action, inclusion: { in: ACTIONS }
  validate { errors.add(:base, "precisa de autor (usuário ou operador)") if actor_id.nil? && operator_id.nil? }
  before_validation { self.occurred_at ||= Time.current }

  def readonly? = persisted?
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "audit_logs é append-only" }
end
