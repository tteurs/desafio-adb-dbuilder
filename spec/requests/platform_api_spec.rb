require "rails_helper"

# Backoffice da plataforma (SDD §14.6): perfis, catálogo com evals como porta, plano por tenant, auditoria.
RSpec.describe "Backoffice: API da plataforma", type: :request do
  let(:ops) { create_operator(role: "ops") }
  let(:support) { create_operator(role: "support") }
  let(:h_ops) { auth(ops.last) }
  let(:h_sup) { auth(support.last) }
  let(:candidate_params) do
    { key: "orbita-pro-2", display_name: "Órbita Pro 2", adapter: "orbita_pro", tier: "pro",
      price_in_per_1k: "0.0100", price_out_per_1k: "0.0300" }
  end

  def json = response.parsed_body

  it "sem sessão: 401 em tudo" do
    get "/platform/v1/overview"
    expect(response).to have_http_status(:unauthorized)
  end

  describe "perfis" do
    it "support lê tudo" do
      %w[/platform/v1/overview /platform/v1/llm_models /platform/v1/tenants /platform/v1/audit_logs].each do |path|
        get path, headers: h_sup
        expect(response).to have_http_status(:ok), path
      end
    end

    it "support não altera nada" do
      model = llm_model("orbita-pro")
      tenant = create_tenant
      [ [ :post, "/platform/v1/llm_models", candidate_params ], [ :patch, "/platform/v1/llm_models/#{model.id}", { price_out_per_1k: "1" } ],
        [ :post, "/platform/v1/llm_models/#{model.id}/eval_runs", {} ], [ :post, "/platform/v1/llm_models/#{model.id}/activate", {} ],
        [ :post, "/platform/v1/llm_models/#{model.id}/deprecate", {} ], [ :post, "/platform/v1/tenants", { name: "X", slug: "x" } ],
        [ :put, "/platform/v1/tenants/#{tenant.id}/grants/#{model.id}", {} ],
        [ :delete, "/platform/v1/tenants/#{tenant.id}/grants/#{model.id}", {} ] ].each do |verb, path, body|
        send(verb, path, params: body, headers: h_sup, as: :json)
        expect(response).to have_http_status(:forbidden), "#{verb} #{path} deu #{response.status}"
      end
      expect(model.reload.status).to eq("active")
      expect(LlmModel.exists?(key: "orbita-pro-2")).to be false
    end
  end

  describe "catálogo e evals como porta" do
    it "novo modelo entra em teste; sem eval não ativa; com eval aprovado ativa; tudo auditado" do
      post "/platform/v1/llm_models", params: candidate_params, headers: h_ops, as: :json
      expect(response).to have_http_status(:created)
      expect(json["status"]).to eq("testing")
      id = json["id"]

      post "/platform/v1/llm_models/#{id}/activate", headers: h_ops
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "code")).to eq("eval_required")

      post "/platform/v1/llm_models/#{id}/eval_runs", headers: h_ops
      expect(response).to have_http_status(:created)
      expect(json).to include("passed" => true, "score" => 1.0)

      post "/platform/v1/llm_models/#{id}/activate", headers: h_ops
      expect(json["status"]).to eq("active")
      expect(PlatformAuditLog.pluck(:action)).to include("platform.model.created", "platform.model.evaluated", "platform.model.activated")
    end

    it "status não muda por PATCH (não dá para pular a porta)" do
      post "/platform/v1/llm_models", params: candidate_params, headers: h_ops, as: :json
      patch "/platform/v1/llm_models/#{json['id']}", params: { status: "active" }, headers: h_ops, as: :json
      expect(LlmModel.find_by!(key: "orbita-pro-2").status).to eq("testing")
    end

    it "mudar o preço de um modelo ativo o devolve a teste" do
      model = llm_model("orbita-pro")
      patch "/platform/v1/llm_models/#{model.id}", params: { price_out_per_1k: "0.0400" }, headers: h_ops, as: :json
      expect(json["status"]).to eq("testing")
    end

    it "candidato reprovado nos evals não ativa" do
      post "/platform/v1/llm_models", params: candidate_params.merge(adapter: "orbita_lite"), headers: h_ops, as: :json
      id = json["id"]
      post "/platform/v1/llm_models/#{id}/eval_runs", headers: h_ops
      expect(json["passed"]).to be false
      post "/platform/v1/llm_models/#{id}/activate", headers: h_ops
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "desativar tira o modelo do roteamento" do
      _, token = create_user(team: create_team(tenant: create_tenant))
      post "/platform/v1/llm_models/#{llm_model('orbita-pro').id}/deprecate", headers: h_ops
      get "/v1/models", headers: auth(token)
      expect(json["data"].map { _1["key"] }).to eq(%w[orbita-lite])
    end
  end

  describe "plano do tenant (concessões)" do
    let(:tenant) { create_tenant(grants: false) }

    it "conceder e remover; remover apaga as políticas do tenant para o modelo" do
      pro = llm_model("orbita-pro")
      put "/platform/v1/tenants/#{tenant.id}/grants/#{pro.id}", headers: h_ops
      expect(json["models"]).to eq(%w[orbita-pro])
      ModelPolicy.create!(tenant:, llm_model: pro, team: create_team(tenant:), effect: "deny")

      delete "/platform/v1/tenants/#{tenant.id}/grants/#{pro.id}", headers: h_ops
      expect(json["models"]).to eq([])
      expect(ModelPolicy.where(tenant:)).to be_empty
      expect(PlatformAuditLog.pluck(:action)).to include("platform.grant.added", "platform.grant.removed")
    end

    it "não concede modelo desativado" do
      pro = llm_model("orbita-pro")
      pro.deprecate!
      put "/platform/v1/tenants/#{tenant.id}/grants/#{pro.id}", headers: h_ops
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "clientes" do
    let(:body) do
      { name: "Beta", slug: "beta", team: { name: "Geral", monthly_budget_usd: "20" },
        admin: { name: "Bia", email: "bia@beta.example" }, model_ids: [ llm_model("orbita-lite").id ] }
    end

    it "cria cliente com equipe, admin (token uma vez) e plano; o admin já usa a API" do
      post "/platform/v1/tenants", params: body, headers: h_ops, as: :json
      expect(response).to have_http_status(:created)
      token = json["admin_api_token"]
      expect(json["models"]).to eq(%w[orbita-lite])

      get "/v1/admin/teams", headers: auth(token)
      expect(response).to have_http_status(:ok)
      expect(PlatformAuditLog.last.to_json).not_to include(token)
    end

    it "dados incompletos: 422 e nada criado" do
      expect { post "/platform/v1/tenants", params: body.except(:admin), headers: h_ops, as: :json }.not_to change(Tenant, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "overview soma custo por tenant e modelo e alerta equipes em aviso ou bloqueadas" do
    tenant = create_tenant
    team = create_team(tenant:, budget: "0.000100")
    user, = create_user(team:)
    AiRequest.create!(tenant:, team:, user:, prompt_masked: "x", model: "orbita-lite", complexity: 0, status: "completed", cost_usd: "0.000090")

    get "/platform/v1/overview", headers: h_sup
    row = json["tenants"].find { _1["id"] == tenant.id }
    expect(row).to include("requests" => 1, "cost_usd" => "0.000090", "by_model" => { "orbita-lite" => "0.000090" })
    expect(row["alerts"].first).to include("team_id" => team.id, "status" => "warning")
  end
end
