require "rails_helper"

# Acesso assistido (SDD §14.7): só leitura, com prazo e motivo, registrado também no log do cliente.
RSpec.describe "Acesso assistido", type: :request do
  let(:tenant) { create_tenant }
  let(:team) { create_team(tenant:) }
  let!(:admin_pair) { create_user(team:, role: "admin") }
  let(:member_pair) { create_user(team:) }
  let(:support) { create_operator(role: "support") }
  let(:reason) { "Chamado #123: cliente não vê o relatório" }

  def json = response.parsed_body

  def open_access(operator_token: support.last, minutes: 15, why: reason)
    post "/platform/v1/tenants/#{tenant.id}/impersonations", params: { reason: why, minutes: }, headers: auth(operator_token), as: :json
  end

  def imp_token
    open_access
    json["token"]
  end

  it "vê o tenant como admin: usuários e auditoria, mas não o conteúdo dos pedidos" do
    member, member_token = member_pair
    post "/v1/requests", params: { prompt: "Qual o prazo?", task_type: "qa" }, headers: auth(member_token), as: :json
    req_id = json["id"]
    token = imp_token

    get "/v1/admin/users", headers: auth(token)
    expect(json["data"].map { _1["id"] }).to include(member.id)
    get "/v1/audit_logs", headers: auth(token)
    expect(json["data"].map { _1["actor_id"] }).to include(member.id)
    expect(json["data"].map { _1["ai_request_id"] }).to include(req_id)

    get "/v1/requests/#{req_id}", headers: auth(token)
    expect(response).to have_http_status(:forbidden)
    expect(json.dig("error", "code")).to eq("content_restricted")
    expect(response.body).not_to include("Qual o prazo")
  end

  it "não altera nada: toda escrita é 403 read_only" do
    token = imp_token
    member, = member_pair
    [ [ :post, "/v1/requests", { prompt: "oi", task_type: "qa" } ], [ :post, "/v1/admin/teams", { name: "X" } ],
      [ :patch, "/v1/admin/users/#{member.id}", { role: "admin" } ], [ :post, "/v1/admin/users/#{member.id}/rotate_token", {} ],
      [ :post, "/v1/admin/model_policies", { llm_model_id: llm_model("orbita-pro").id, team_id: team.id, effect: "deny" } ] ].each do |verb, path, body|
      send(verb, path, params: body, headers: auth(token), as: :json)
      expect(response).to have_http_status(:forbidden), "#{verb} #{path} deu #{response.status}"
      expect(json.dig("error", "code")).to eq("read_only")
    end
    expect(member.reload.role).to eq("member")
  end

  it "não vê outro tenant" do
    other_team = create_team(tenant: create_tenant)
    _, other_token = create_user(team: other_team)
    post "/v1/requests", params: { prompt: "Qual o prazo?", task_type: "qa" }, headers: auth(other_token), as: :json
    other_req = json["id"]

    get "/v1/audit_logs", headers: auth(imp_token)
    expect(json["data"].map { _1["ai_request_id"] }).not_to include(other_req)
    get "/v1/admin/users", headers: auth(imp_token)
    expect(json["data"].map { _1["id"] }).not_to include(other_team.users.first.id)
  end

  it "expira no prazo pedido" do
    open_access(minutes: 5)
    token = json["token"]
    travel 6.minutes do
      get "/v1/admin/users", headers: auth(token)
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it "exige motivo e dura no máximo 30 min" do
    open_access(why: "curto")
    expect(response).to have_http_status(:unprocessable_content)
    open_access(minutes: 120)
    expect(response).to have_http_status(:unprocessable_content)
    expect(Impersonation.count).to eq(0)
  end

  it "o cliente vê na própria auditoria quem entrou, quando e por quê" do
    open_access
    get "/v1/audit_logs", headers: auth(admin_pair.last)
    entry = json["data"].find { _1["action"] == "platform.impersonation.started" }
    expect(entry).to include("operator_id" => support.first.id, "actor_id" => nil)
    expect(entry["metadata"]).to include("reason" => reason, "operator" => "Op")
    expect(PlatformAuditLog.pluck(:action)).to include("platform.impersonation.started")
  end

  it "quem abriu encerra; outro support não; encerrado não vale mais" do
    open_access
    id, token = json.values_at("id", "token")
    other = create_operator(role: "support")
    delete "/platform/v1/impersonations/#{id}", headers: auth(other.last)
    expect(response).to have_http_status(:forbidden)

    delete "/platform/v1/impersonations/#{id}", headers: auth(support.last)
    expect(response).to have_http_status(:no_content)
    get "/v1/admin/users", headers: auth(token)
    expect(response).to have_http_status(:unauthorized)
  end

  it "operador desativado perde o acesso assistido na hora" do
    token = imp_token
    support.first.update!(disabled_at: Time.current)
    get "/v1/admin/users", headers: auth(token)
    expect(response).to have_http_status(:unauthorized)
  end

  it "rotas que dependem de um usuário real recusam o acesso assistido" do
    get "/v1/budget", headers: auth(imp_token)
    expect(response).to have_http_status(:forbidden)
  end
end
