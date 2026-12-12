require "rails_helper"

# Regras de negócio das políticas (SDD §14.3): o roteador nunca usa modelo negado.
RSpec.describe "Políticas de modelo no pedido", type: :request do
  let(:tenant) { create_tenant }
  let(:team) { create_team(tenant:) }
  let(:review) { "Revise este diff:\n```\ndiff --git a/x.rb b/x.rb\n+ User.where(\"name = '\#{params[:q]}'\")\n```" }

  it "equipe com o pro negado: revisão vai para o lite e /v1/models não mostra o pro" do
    ModelPolicy.create!(tenant:, llm_model: llm_model("orbita-pro"), team:, effect: "deny")
    _, token = create_user(team:)

    post "/v1/requests", params: { prompt: review, task_type: "code_review" }, headers: auth(token), as: :json
    expect(response.parsed_body["model"]).to eq("orbita-lite")

    get "/v1/models", headers: auth(token)
    expect(response.parsed_body["data"].map { _1["key"] }).to eq(%w[orbita-lite])
  end

  it "usuário com tudo negado: 403 no_model_allowed" do
    user, token = create_user(team:)
    tenant.llm_models.each { |m| ModelPolicy.create!(tenant:, llm_model: m, user:, effect: "deny") }

    post "/v1/requests", params: { prompt: "Qual o prazo?", task_type: "qa" }, headers: auth(token), as: :json
    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body.dig("error", "code")).to eq("no_model_allowed")
  end

  it "o colega da mesma equipe sem política pessoal segue com o pro" do
    blocked, = create_user(team:)
    ModelPolicy.create!(tenant:, llm_model: llm_model("orbita-pro"), user: blocked, effect: "deny")
    _, token = create_user(team:)

    post "/v1/requests", params: { prompt: review, task_type: "code_review" }, headers: auth(token), as: :json
    expect(response.parsed_body["model"]).to eq("orbita-pro")
  end

  it "/v1/models exige autenticação" do
    get "/v1/models"
    expect(response).to have_http_status(:unauthorized)
  end
end
