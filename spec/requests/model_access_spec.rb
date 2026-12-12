require "rails_helper"

# Regras de negócio do catálogo (SDD §14.1 e §14.3): negar por padrão, nível por complexidade, preço do catálogo.
RSpec.describe "Acesso a modelos no pedido", type: :request do
  let(:review) { "Revise este diff:\n```\ndiff --git a/x.rb b/x.rb\n+ User.where(\"name = '\#{params[:q]}'\")\n```" }

  def post_request(token, prompt, task_type)
    post "/v1/requests", params: { prompt:, task_type: }, headers: auth(token), as: :json
  end

  it "tenant sem nenhuma concessão não usa modelo nenhum: 403 e nada gravado" do
    team = create_team(tenant: create_tenant(grants: false))
    _, token = create_user(team:)

    expect { post_request(token, "Qual o prazo?", "qa") }.not_to change(AiRequest, :count)
    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body.dig("error", "code")).to eq("no_model_allowed")
  end

  it "só o lite concedido: revisão de código cai no lite e o motivo registra o fallback" do
    tenant = create_tenant(grants: false)
    tenant.tenant_model_grants.create!(llm_model: llm_model("orbita-lite"))
    _, token = create_user(team: create_team(tenant:))

    post_request(token, review, "code_review")
    expect(response).to have_http_status(:created)
    expect(response.parsed_body["model"]).to eq("orbita-lite")
    expect(AuditLog.last.metadata["routing_reason"]).to end_with("policy_fallback")
  end

  it "modelo desativado nunca é roteado, mesmo concedido" do
    tenant = create_tenant
    llm_model("orbita-pro").update!(status: "deprecated")
    _, token = create_user(team: create_team(tenant:))

    post_request(token, review, "code_review")
    expect(response.parsed_body["model"]).to eq("orbita-lite")
  end

  it "o custo usa o preço do catálogo" do
    tenant = create_tenant
    _, token = create_user(team: create_team(tenant:))
    post_request(token, "Qual o prazo?", "qa")
    before = BigDecimal(response.parsed_body.dig("usage", "cost_usd"))

    llm_model("orbita-lite").update!(price_in_per_1k: "0.0010", price_out_per_1k: "0.0030")
    post_request(token, "Qual o prazo?", "qa")
    expect(BigDecimal(response.parsed_body.dig("usage", "cost_usd"))).to eq(before * 2)
  end

  it "entre dois modelos do mesmo nível concedidos, usa o mais barato" do
    tenant = create_tenant
    cheap = LlmModel.create!(key: "pro-barato", display_name: "Pro barato", adapter: "orbita_pro", tier: "pro",
                             price_in_per_1k: "0.005", price_out_per_1k: "0.01", status: "active")
    tenant.tenant_model_grants.create!(llm_model: cheap)
    _, token = create_user(team: create_team(tenant:))

    post_request(token, review, "code_review")
    expect(response.parsed_body["model"]).to eq("pro-barato")
  end

  it "um modelo concedido a outro tenant não vale para mim" do
    other = create_tenant
    pilot = LlmModel.create!(key: "pro-piloto", display_name: "Piloto", adapter: "orbita_pro", tier: "pro",
                             price_in_per_1k: "0.001", price_out_per_1k: "0.001")
    other.tenant_model_grants.create!(llm_model: pilot)
    _, token = create_user(team: create_team(tenant: create_tenant))

    post_request(token, review, "code_review")
    expect(response.parsed_body["model"]).to eq("orbita-pro")
  end
end
