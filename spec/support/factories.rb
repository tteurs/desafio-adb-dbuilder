# Fábricas mínimas, sem gem extra.
module Factories
  def create_tenant(slug: "t#{SecureRandom.hex(3)}")
    Tenant.create!(name: slug.capitalize, slug:)
  end

  def create_team(tenant:, budget: "10.00", warn: 80, name: "Equipe #{SecureRandom.hex(2)}")
    tenant.teams.create!(name:, monthly_budget_usd: budget, warn_threshold_pct: warn)
  end

  def create_user(team:, role: "member", token: "tok-#{SecureRandom.hex(6)}")
    user = team.tenant.users.create!(team:, role:, name: "U", email: "#{SecureRandom.hex(4)}@ex.com", api_token: token)
    [ user, token ]
  end

  def auth(token) = { "Authorization" => "Bearer #{token}" }
end

RSpec.configure { |c| c.include Factories }
