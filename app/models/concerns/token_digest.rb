require "digest"

# Um lugar só para o digest de segredos guardados no banco: token de usuário, chave e sessão de operador,
# acesso assistido. SHA-256 sem sal basta porque o segredo é aleatório e longo (32 bytes), não uma senha.
module TokenDigest
  def self.call(secret) = Digest::SHA256.hexdigest(secret.to_s)
end
