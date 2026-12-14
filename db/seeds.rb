# Dados de demonstração (SDD §12). Tokens legíveis SÓ para demo local.
# Em produção, tokens previsíveis e o segredo MFA público deste arquivo seriam uma porta aberta: o seed recusa.
abort "db/seeds.rb: dados de demonstração não rodam em produção." if Rails.env.production?

DEMO = [
  { tenant: [ "Vértice", "vertice" ], teams: [
    { name: "Jurídico", budget: "10.00", users: [ [ "ana", "admin" ], [ "bruno", "member" ] ] },
    { name: "Plataforma", budget: "50.00", users: [ [ "carla", "member" ] ] }
  ] },
  { tenant: [ "Acme", "acme" ], teams: [
    { name: "Financeiro", budget: "0.02", users: [ [ "diego", "admin" ] ] }
  ] }
].freeze

LlmCatalog.ensure_defaults!

puts "Tokens de demonstração:"
DEMO.each do |t|
  tenant = Tenant.find_or_create_by!(slug: t[:tenant][1]) { |x| x.name = t[:tenant][0] }
  LlmCatalog.grant_active!(tenant)
  t[:teams].each do |tm|
    team = tenant.teams.find_or_create_by!(name: tm[:name]) { |x| x.monthly_budget_usd = tm[:budget] }
    tm[:users].each do |(name, role)|
      token = "#{tenant.slug}-#{name}-token"
      tenant.users.find_or_create_by!(email: "#{name}@#{tenant.slug}.example") do |u|
        u.name = name.capitalize
        u.team = team
        u.role = role
        u.api_token = token
      end
      puts "  #{tenant.name.ljust(8)} #{team.name.ljust(11)} #{name.ljust(6)} #{role.ljust(7)} #{token}"
    end
  end
end

# Modelo candidato em teste (não concedido a ninguém): para demonstrar evals como porta no backoffice.
LlmModel.find_or_create_by!(key: "orbita-pro-2") do |m|
  m.assign_attributes(display_name: "Órbita Pro 2 (candidato)", adapter: "orbita_pro", tier: "pro",
                      price_in_per_1k: "0.0080", price_out_per_1k: "0.0240", status: "testing")
end

# Operadores do backoffice. Chaves e segredos MFA FIXOS só para demo local; em produção use
# `bin/rails platform:operator`, que gera segredos aleatórios e mostra uma vez.
DEMO_OTP_SECRET = "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP".freeze
puts "\nOperadores do backoffice (demo; código MFA: bin/rails platform:otp SECRET=#{DEMO_OTP_SECRET}):"
[ [ "Olivia", "olivia@orbita.dev", "ops" ], [ "Sergio", "sergio@orbita.dev", "support" ] ].each do |(name, email, role)|
  key = "opk-demo-#{name.downcase}"
  Operator.find_or_create_by!(email:) do |o|
    o.assign_attributes(name:, role:, api_key_digest: TokenDigest.call(key), otp_secret: DEMO_OTP_SECRET)
  end
  puts "  #{name.ljust(7)} #{role.ljust(8)} #{key}"
end
