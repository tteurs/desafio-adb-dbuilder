require "rails_helper"

RSpec.describe Team do
  let(:tenant) { create_tenant }

  it "valida orçamento não negativo e limiar entre 1 e 100" do
    expect(tenant.teams.new(name: "A", monthly_budget_usd: -1)).not_to be_valid
    expect(tenant.teams.new(name: "A", monthly_budget_usd: 1, warn_threshold_pct: 0)).not_to be_valid
    expect(tenant.teams.new(name: "A", monthly_budget_usd: 1, warn_threshold_pct: 101)).not_to be_valid
    expect(tenant.teams.new(name: "A", monthly_budget_usd: 0, warn_threshold_pct: 80)).to be_valid
  end

  it "usa 80% como limiar padrão" do
    expect(tenant.teams.create!(name: "A").warn_threshold_pct).to eq(80)
  end

  it "gasto do mês não mistura equipes" do
    team = create_team(tenant:)
    other = create_team(tenant:)
    user, = create_user(team: other)
    AiRequest.create!(tenant:, team: other, user:, prompt_masked: "x", model: "orbita-lite",
                      complexity: 0.1, status: "completed", cost_usd: 1)
    expect(team.spent_usd).to eq(0)
    expect(other.spent_usd).to eq(1)
  end
end
