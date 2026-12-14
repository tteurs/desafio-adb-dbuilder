# Sessão do backoffice: curta (30 min), revogável; no banco só o SHA-256 do token (SDD §14.6).
class OperatorSession < ApplicationRecord
  TTL = 30.minutes

  belongs_to :operator

  scope :live, -> { where(revoked_at: nil).where("expires_at > ?", Time.current) }

  def self.start!(operator)
    token = "ops_#{SecureRandom.urlsafe_base64(32)}"
    session = create!(operator:, token_digest: TokenDigest.call(token), expires_at: TTL.from_now)
    [ session, token ]
  end

  def self.find_live(token)
    return nil if token.blank?
    live.includes(:operator).find_by(token_digest: TokenDigest.call(token))&.then { |s| s.operator.disabled_at ? nil : s }
  end

  def revoke! = update!(revoked_at: Time.current)
end
