require "digest"

class User < ApplicationRecord
  ROLES = %w[member admin].freeze

  belongs_to :tenant
  belongs_to :team
  has_many :ai_requests, dependent: :restrict_with_exception

  validates :email, :name, :api_token_digest, presence: true
  validates :role, inclusion: { in: ROLES }
  validates :email, uniqueness: { scope: :tenant_id, case_sensitive: false }
  validate :team_belongs_to_same_tenant

  def self.digest_token(token) = Digest::SHA256.hexdigest(token.to_s)

  # Usuário desativado não autentica (SDD §14.2).
  def self.find_by_token(token)
    return nil if token.blank?
    active.find_by(api_token_digest: digest_token(token))
  end

  # Token novo, mostrado uma vez: no banco só o SHA-256.
  def self.generate_token = "orb_#{SecureRandom.urlsafe_base64(32)}"

  scope :active, -> { where(disabled_at: nil) }

  def api_token=(token)
    self.api_token_digest = self.class.digest_token(token)
  end

  def admin? = role == "admin"
  def disabled? = disabled_at.present?

  def as_admin_json
    { id:, name:, email:, role:, team_id:, disabled: disabled?, created_at: created_at.utc.iso8601 }
  end

  private

  def team_belongs_to_same_tenant
    errors.add(:team, "deve ser do mesmo tenant") if team && team.tenant_id != tenant_id
  end
end
