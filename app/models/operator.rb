require "digest"

# Pessoa da plataforma (SDD §14.6). Não pertence a tenant. Entra com chave + código MFA.
class Operator < ApplicationRecord
  ROLES = %w[support ops].freeze

  encrypts :otp_secret

  has_many :operator_sessions, dependent: :restrict_with_exception

  validates :name, :email, :api_key_digest, :otp_secret, presence: true
  validates :email, uniqueness: { case_sensitive: false }
  validates :role, inclusion: { in: ROLES }

  scope :active, -> { where(disabled_at: nil) }

  def self.digest(secret) = Digest::SHA256.hexdigest(secret.to_s)

  def self.find_by_api_key(key)
    return nil if key.blank?
    active.find_by(api_key_digest: digest(key))
  end

  # Cria o operador e devolve os segredos UMA vez: chave de API e segredo do MFA.
  def self.provision!(name:, email:, role:, api_key: "opk_#{SecureRandom.urlsafe_base64(32)}", otp_secret: Totp.generate_secret)
    operator = create!(name:, email:, role:, api_key_digest: digest(api_key), otp_secret:)
    [ operator, api_key, otp_secret ]
  end

  def ops? = role == "ops"

  # Confere o código e grava o passo usado, com lock: o mesmo código não entra duas vezes.
  def consume_otp!(code)
    with_lock do
      step = Totp.verify(otp_secret, code, after_step: last_otp_step)
      return false unless step
      update!(last_otp_step: step)
      true
    end
  end

  def as_api_json = { id:, name:, email:, role: }
end
