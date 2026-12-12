require "openssl"

# TOTP (RFC 6238): HMAC-SHA1, passo de 30 s, 6 dígitos, tolerância de 1 passo para relógio atrasado.
module Totp
  STEP = 30
  DIGITS = 6
  DRIFT = 1

  module_function

  def generate_secret = Base32.encode(SecureRandom.random_bytes(20))

  def code(secret, at: Time.current, digits: DIGITS) = at_step(secret, at.to_i / STEP, digits)

  def at_step(secret, step, digits = DIGITS)
    hmac = OpenSSL::HMAC.digest("SHA1", Base32.decode(secret), [ step ].pack("Q>"))
    offset = hmac[-1].ord & 0x0f
    value = hmac[offset, 4].unpack1("N") & 0x7fffffff
    (value % (10**digits)).to_s.rjust(digits, "0")
  end

  # Devolve o passo aceito (para impedir reuso) ou nil. after_step: último passo já usado.
  def verify(secret, code, at: Time.current, after_step: nil)
    return nil unless code.to_s.match?(/\A\d{#{DIGITS}}\z/)
    now = at.to_i / STEP
    (now - DRIFT..now + DRIFT).find do |step|
      (after_step.nil? || step > after_step) && ActiveSupport::SecurityUtils.secure_compare(at_step(secret, step), code.to_s)
    end
  end

  def provisioning_uri(secret, label, issuer: "Orbita")
    "otpauth://totp/#{ERB::Util.url_encode(issuer)}:#{ERB::Util.url_encode(label)}" \
      "?secret=#{secret}&issuer=#{ERB::Util.url_encode(issuer)}&digits=#{DIGITS}&period=#{STEP}"
  end
end
