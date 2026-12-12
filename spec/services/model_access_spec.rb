require "rails_helper"

RSpec.describe ModelAccess do
  let(:tenant) { create_tenant }
  let(:team) { create_team(tenant:) }
  let(:user) { create_user(team:).first }
  let(:pro) { llm_model("orbita-pro") }

  def keys = described_class.allowed_for(user).map(&:key)

  it "sem política, tudo que foi concedido vale" do
    expect(keys).to eq(%w[orbita-lite orbita-pro])
  end

  it "deny na equipe tira o modelo de todos da equipe" do
    ModelPolicy.create!(tenant:, llm_model: pro, team:, effect: "deny")
    expect(keys).to eq(%w[orbita-lite])
  end

  it "a política do usuário vence a da equipe (o mais específico vale)" do
    ModelPolicy.create!(tenant:, llm_model: pro, team:, effect: "deny")
    ModelPolicy.create!(tenant:, llm_model: pro, user:, effect: "allow")
    expect(keys).to eq(%w[orbita-lite orbita-pro])
  end

  it "allow do usuário não libera modelo fora do plano" do
    tenant.tenant_model_grants.find_by!(llm_model: pro).destroy!
    expect(keys).to eq(%w[orbita-lite])
  end

  it "política de outra equipe não me afeta" do
    ModelPolicy.create!(tenant:, llm_model: pro, team: create_team(tenant:), effect: "deny")
    expect(keys).to include("orbita-pro")
  end
end
