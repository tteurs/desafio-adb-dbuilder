require "rails_helper"

RSpec.describe User do
  let(:tenant) { create_tenant }
  let(:team) { create_team(tenant:) }

  it "guarda só o digest do token e encontra o usuário pelo token" do
    user, token = create_user(team:, token: "segredo-123")
    expect(user.api_token_digest).not_to include("segredo")
    expect(User.find_by_token(token)).to eq(user)
  end

  it "não encontra usuário com token vazio ou errado" do
    create_user(team:)
    expect(User.find_by_token(nil)).to be_nil
    expect(User.find_by_token("")).to be_nil
    expect(User.find_by_token("outro")).to be_nil
  end

  it "não aceita equipe de outro tenant" do
    foreign_team = create_team(tenant: create_tenant)
    user = tenant.users.new(team: foreign_team, name: "X", email: "x@x.com", api_token: "t")
    expect(user).not_to be_valid
    expect(user.errors[:team]).to be_present
  end

  it "aceita só os papéis member e admin" do
    user, = create_user(team:)
    expect(user).not_to be_admin
    user.role = "root"
    expect(user).not_to be_valid
  end
end
