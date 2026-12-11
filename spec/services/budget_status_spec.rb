require "rails_helper"

RSpec.describe BudgetStatus do
  let(:team) { create_team(tenant: create_tenant, budget: "10.00") }

  it { expect(described_class.for(team, spent_usd: 1).status).to eq("ok") }
  it { expect(described_class.for(team, spent_usd: 8).status).to eq("warning") }
  it { expect(described_class.for(team, spent_usd: 10).status).to eq("blocked") }

  it "trata limite zero como sem acesso" do
    team.update!(monthly_budget_usd: 0)
    expect(described_class.for(team).status).to eq("blocked")
  end

  it "só soma pedidos atendidos do mês corrente" do
    user, = create_user(team:)
    base = { tenant: team.tenant, team:, user:, prompt_masked: "x", model: "orbita-lite", complexity: 0.1 }
    AiRequest.create!(base.merge(status: "completed", cost_usd: 2))
    AiRequest.create!(base.merge(status: "blocked", cost_usd: 5))
    AiRequest.create!(base.merge(status: "completed", cost_usd: 3, created_at: 2.months.ago))
    expect(team.spent_usd).to eq(2)
  end
end
