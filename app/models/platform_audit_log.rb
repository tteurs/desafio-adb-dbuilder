# Trilha da plataforma: append-only, sem segredos (SDD §14.6).
class PlatformAuditLog < ApplicationRecord
  belongs_to :operator, optional: true

  validates :action, presence: true
  before_validation { self.occurred_at ||= Time.current }

  def readonly? = persisted?
  before_destroy { raise ActiveRecord::ReadOnlyRecord, "platform_audit_logs é append-only" }

  def as_api_json
    { id:, operator_id:, action:, target_type:, target_id:, metadata:, occurred_at: occurred_at.utc.iso8601 }
  end
end
