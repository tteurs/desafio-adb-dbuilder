# Fábricas mínimas, sem gem extra.
module Factories
  # Por padrão o tenant recebe todos os modelos ativos do catálogo (como no seed); grants: false = nenhum.
  def create_tenant(slug: "t#{SecureRandom.hex(3)}", grants: true)
    tenant = Tenant.create!(name: slug.capitalize, slug:)
    LlmCatalog.grant_active!(tenant) if grants
    tenant
  end

  def llm_model(key) = LlmModel.find_by!(key:)

  # Operador com sessão aberta (passou pelo MFA). Devolve [operator, token de sessão].
  def create_operator(role: "ops")
    operator, = Operator.provision!(name: "Op", email: "#{SecureRandom.hex(4)}@orbita.dev", role:)
    _, token = OperatorSession.start!(operator)
    [ operator, token ]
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

RSpec.configure do |c|
  c.include Factories
  c.include ActiveSupport::Testing::TimeHelpers
  # O catálogo de fábrica existe em todo teste (o schema.rb não carrega dados).
  c.before(:suite) { LlmCatalog.ensure_defaults! }
  c.before { Rails.cache.clear }
end

RSpec::Matchers.define_negated_matcher :not_change, :change
