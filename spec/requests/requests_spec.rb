require "rails_helper"

RSpec.describe "POST/GET /v1/requests", type: :request do
  let(:tenant) { create_tenant }
  let(:team) { create_team(tenant:, budget: "10.00") }
  let!(:user_and_token) { create_user(team:) }
  let(:user) { user_and_token[0] }
  let(:token) { user_and_token[1] }
  let(:json) { JSON.parse(response.body) }

  def post_request(prompt: "Qual o prazo?", task_type: "qa", client: "office", tok: token)
    post "/v1/requests", params: { prompt:, task_type:, client: }, headers: auth(tok), as: :json
  end

  it "recusa sem token" do
    post "/v1/requests", params: { prompt: "oi" }, as: :json
    expect(response).to have_http_status(:unauthorized)
    expect(json.dig("error", "code")).to eq("unauthorized")
  end

  it "atende ponta a ponta, mascara PII e grava auditoria sem conteúdo" do
    expect { post_request(prompt: "Responda: o e-mail de ana@x.com chegou?") }
      .to change(AiRequest, :count).by(1).and change(AuditLog, :count).by(1)

    expect(response).to have_http_status(:created)
    expect(json).to include("model" => "orbita-lite", "status" => "completed")
    expect(json.dig("pii", "masked_count")).to eq(1)
    expect(json.dig("budget", "status")).to eq("ok")

    req = AiRequest.last
    expect(req.prompt_masked).not_to include("ana@x.com")
    log = AuditLog.last
    expect(log).to have_attributes(action: "request.completed", actor_id: user.id, tenant_id: tenant.id, model: "orbita-lite")
    expect(log.cost_usd).to eq(req.cost_usd)
    expect(log.metadata.to_s).not_to include("ana@x.com")
  end

  it "valida entrada" do
    post_request(prompt: "", task_type: "poesia")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig("error", "message")).to include("prompt", "task_type")
  end

  it "avisa ao passar do limiar e registra budget.warning uma única vez no mês" do
    AiRequest.create!(tenant:, team:, user:, prompt_masked: "x", model: "orbita-lite", complexity: 0.1,
                      status: "completed", cost_usd: "8.50") # 85% do orçamento já gasto
    post_request
    expect(json.dig("budget", "status")).to eq("warning")
    expect(json["warnings"].first).to include("85")
    post_request
    warnings = AuditLog.where(team:, action: "budget.warning").count
    expect(warnings).to eq(1)
  end

  it "bloqueia com 402 quando o pedido estouraria o orçamento, sem chamar o modelo" do
    team.update!(monthly_budget_usd: "0.000010")
    expect_any_instance_of(LlmAdapters::OrbitaLite).not_to receive(:complete)

    post_request
    expect(response).to have_http_status(:payment_required)
    expect(json.dig("error", "code")).to eq("budget_exceeded")
    expect(json.dig("error", "budget", "limit_usd")).to eq("0.000010")
    expect(AiRequest.last.status).to eq("blocked")
    expect(AuditLog.last.action).to eq("request.blocked")
  end

  describe "isolamento entre tenants" do
    let(:other_tenant) { create_tenant }
    let(:other_team) { create_team(tenant: other_tenant) }
    let!(:other) { create_user(team: other_team, role: "admin") }

    it "não deixa um tenant ler pedido do outro (404, não 403)" do
      post_request
      id = json["id"]
      get "/v1/requests/#{id}", headers: auth(other[1])
      expect(response).to have_http_status(:not_found)
    end

    it "ignora tenant_id enviado no corpo: o tenant vem do token" do
      post "/v1/requests", params: { prompt: "oi", tenant_id: other_tenant.id }, headers: auth(token), as: :json
      expect(AiRequest.last.tenant_id).to eq(tenant.id)
    end
  end

  it "member não vê pedido de colega; admin do tenant vê" do
    colleague, colleague_token = create_user(team:)
    _admin, admin_token = create_user(team:, role: "admin")
    post_request(tok: colleague_token)
    id = json["id"]

    get "/v1/requests/#{id}", headers: auth(token)
    expect(response).to have_http_status(:not_found)
    get "/v1/requests/#{id}", headers: auth(admin_token)
    expect(response).to have_http_status(:ok)
    expect(json["id"]).to eq(id)
    expect(colleague.ai_requests.count).to eq(1)
  end
end
