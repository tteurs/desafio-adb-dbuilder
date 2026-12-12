# Dados de demonstração (SDD §12). Tokens legíveis SÓ para demo local.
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
