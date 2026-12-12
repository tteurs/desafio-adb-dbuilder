require "rails_helper"

RSpec.describe ModelPolicy do
  let!(:tenant) { create_tenant }
  let(:team) { create_team(tenant:) }
  let(:pro) { llm_model("orbita-pro") }

  def policy(**attrs) = ModelPolicy.new({ tenant:, llm_model: pro, team:, effect: "deny" }.merge(attrs))

  it "aceita restrição por equipe sobre modelo concedido" do
    expect(policy).to be_valid
  end

  it "exige equipe OU usuário, não os dois nem nenhum" do
    user, = create_user(team:)
    expect(policy(team: nil)).not_to be_valid
    expect(policy(user:)).not_to be_valid
  end

  it "o cliente não amplia além do plano: modelo não concedido é recusado" do
    stranger = LlmModel.create!(key: "fora-do-plano", display_name: "X", adapter: "orbita_pro", tier: "pro",
                                price_in_per_1k: "0.001", price_out_per_1k: "0.001", status: "active")
    p = policy(llm_model: stranger, effect: "allow")
    expect(p).not_to be_valid
    expect(p.errors[:llm_model]).to include("não está no plano da empresa")
  end

  it "equipe ou usuário de outro tenant é recusado" do
    other_team = create_team(tenant: create_tenant)
    other_user, = create_user(team: other_team)
    expect(policy(team: other_team)).not_to be_valid
    expect(policy(team: nil, user: other_user)).not_to be_valid
  end

  it "só allow ou deny, e uma política por equipe e modelo" do
    expect(policy(effect: "maybe")).not_to be_valid
    policy.save!
    expect(policy).not_to be_valid
  end

  it "o banco também barra os dois escopos ao mesmo tempo (check constraint)" do
    user, = create_user(team:)
    expect { policy(user:).save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid)
  end

  it "remover a concessão apaga as políticas do tenant para o modelo" do
    policy.save!
    TenantModelGrant.find_by!(tenant:, llm_model: pro).destroy!
    expect(ModelPolicy.where(tenant:)).to be_empty
  end
end
