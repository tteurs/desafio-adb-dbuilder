require "digest"

class User < ApplicationRecord
  ROLES = %w[member admin].freeze

  belongs_to :tenant
  belongs_to :team
  has_many :ai_requests, dependent: :restrict_with_exception

  validates :email, :name, :api_token_digest, presence: true
  validates :role, inclusion: { in: ROLES }
  validate :team_belongs_to_same_tenant

  def self.digest_token(token) = Digest::SHA256.hexdigest(token.to_s)

  def self.find_by_token(token)
    return nil if token.blank?
    find_by(api_token_digest: digest_token(token))
  end

  def api_token=(token)
    self.api_token_digest = self.class.digest_token(token)
  end

  def admin? = role == "admin"

  private

  def team_belongs_to_same_tenant
    errors.add(:team, "deve ser do mesmo tenant") if team && team.tenant_id != tenant_id
  end
end
