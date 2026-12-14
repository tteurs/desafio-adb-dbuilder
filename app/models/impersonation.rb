# Acesso assistido (SDD §14.7): operador vê o tenant como admin, só leitura, por até 30 min, com motivo.
class Impersonation < ApplicationRecord
  MAX_MINUTES = 30

  belongs_to :operator
  belongs_to :tenant

  validates :reason, length: { minimum: 10, maximum: 500 }
  validate :within_max_duration

  scope :live, -> { where(revoked_at: nil).where("expires_at > ?", Time.current) }

  def self.start!(operator:, tenant:, reason:, minutes: 15)
    token = "imp_#{SecureRandom.urlsafe_base64(32)}"
    minutes = minutes.to_i
    imp = new(operator:, tenant:, reason: reason.to_s.strip, token_digest: TokenDigest.call(token),
              expires_at: (minutes.between?(1, MAX_MINUTES) ? minutes : MAX_MINUTES + 1).minutes.from_now)
    imp.save!
    [ imp, token ]
  end

  def self.find_live(token)
    return nil if token.blank?
    live.includes(:operator, :tenant).find_by(token_digest: TokenDigest.call(token))&.then { |i| i.operator.disabled_at ? nil : i }
  end

  def revoke! = update!(revoked_at: Time.current)

  def as_api_json
    { id:, operator_id:, tenant_id:, reason:, expires_at: expires_at.utc.iso8601, revoked: revoked_at.present? }
  end

  private

  def within_max_duration
    return if expires_at.nil? || expires_at <= (MAX_MINUTES.minutes.from_now + 5.seconds)
    errors.add(:expires_at, "acesso assistido dura de 1 a #{MAX_MINUTES} minutos")
  end
end
