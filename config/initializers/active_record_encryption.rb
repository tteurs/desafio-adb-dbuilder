# Chaves da criptografia de colunas (segredo do MFA dos operadores) derivadas do secret_key_base:
# nenhuma chave fica no código. Em produção o secret_key_base vem do ambiente/credentials.
unless Rails.application.credentials.active_record_encryption.present?
  keygen = Rails.application.key_generator
  derive = ->(purpose) { keygen.generate_key("active_record_encryption/#{purpose}", 32).unpack1("H*") }
  ActiveRecord::Encryption.configure(
    primary_key: derive.call("primary_key"),
    deterministic_key: derive.call("deterministic_key"),
    key_derivation_salt: derive.call("key_derivation_salt")
  )
end
