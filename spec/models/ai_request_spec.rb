require "rails_helper"

RSpec.describe AiRequest do
  let(:team) { create_team(tenant: create_tenant) }
  let(:user) { create_user(team:).first }
  let(:attrs) do
    { tenant: team.tenant, team:, user:, prompt_masked: "x", model: "orbita-lite", complexity: 0.1, status: "completed" }
  end

  it { expect(AiRequest.new(attrs)).to be_valid }

  it "recusa valores fora das listas de client, task_type e status" do
    expect(AiRequest.new(attrs.merge(client: "slack"))).not_to be_valid
    expect(AiRequest.new(attrs.merge(task_type: "poesia"))).not_to be_valid
    expect(AiRequest.new(attrs.merge(status: "pending"))).not_to be_valid
  end

  it "escopo completed ignora bloqueados" do
    AiRequest.create!(attrs)
    AiRequest.create!(attrs.merge(status: "blocked"))
    expect(AiRequest.completed.count).to eq(1)
  end
end
