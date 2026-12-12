# Cabeçalhos de segurança dos arquivos estáticos (painel do cliente e backoffice, SDD §14.8).
# Sem script inline nem de fora, sem iframe, sem cache: as telas lidam com tokens.
Rails.application.config.public_file_server.headers = {
  "content-security-policy" => "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; " \
                               "connect-src 'self'; object-src 'none'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
  "x-content-type-options" => "nosniff",
  "x-frame-options" => "DENY",
  "referrer-policy" => "no-referrer",
  "cache-control" => "no-store"
}
