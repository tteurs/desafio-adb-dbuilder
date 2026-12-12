# Trilha de auditoria append-only: só metadados, nunca conteúdo de prompt/resposta.
class AuditLog < ApplicationRecord
  ACTIONS = %w[
    request.completed request.blocked budget.warning
    admin.team.created admin.team.updated admin.user.created admin.user.updated admin.user.token_rotated
    admin.policy.created admin.policy.deleted
  ].freeze

  belongs_to :tenant
  belongs_to :team
  belongs_to :actor, class_name: "User"
  belongs_to :ai_request, optional: true

  validates :action, inclusion: { in: ACTIONS }
  before_validation { self.occurred_at ||= Time.current }

  def readonly? = persisted?
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "audit_logs é append-only" }
end
