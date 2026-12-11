require "rails_helper"
require Rails.root.join("clients/orbita/office_cli")
require Rails.root.join("clients/orbita/dev_cli")

# Teste de fluxo: percorre o enunciado do desafio (DESAFIO.md) do começo ao fim, pela API HTTP e
# pelas CLIs, num cenário único com dois clientes. Cada bloco cita o requisito que comprova.
RSpec.describe "Fluxo completo do desafio Órbita", type: :request do
  # Método, não `let`: `let` memoriza a primeira resposta e o cenário faz várias requisições.
  def json = JSON.parse(response.body)
  let(:cpf) { "529.982.247-25" }
  let(:email) { "carlos.souza@cliente.com.br" }

  it "cumpre a Parte 1 (Gateway) e a Parte 2 (Office e Dev) ponta a ponta" do
    # ---------- Cenário: dois clientes, cada um com equipe, orçamento e usuários ----------
    vertice = create_tenant(slug: "vertice-fluxo")
    juridico = create_team(tenant: vertice, name: "Jurídico", budget: "10.00")
    ana, ana_token = create_user(team: juridico, role: "admin")
    bruno, bruno_token = create_user(team: juridico)
    plataforma = create_team(tenant: vertice, name: "Plataforma", budget: "50.00")
    carla, carla_token = create_user(team: plataforma)

    acme = create_tenant(slug: "acme-fluxo")
    financeiro = create_team(tenant: acme, name: "Financeiro", budget: "0.02")
    diego, diego_token = create_user(team: financeiro, role: "admin")

    # ---------- Parte 2 · Office: resumir e-mail com dados de cliente ----------
    email_cliente = "Oi, pessoal. O cliente Carlos Souza (#{email}, CPF #{cpf}) aprovou o escopo. " \
                    "Precisamos enviar o cronograma até sexta. A Paula deve confirmar a equipe até quarta."
    code, out, = run_cli(Orbita::OfficeCli, [ "resumir" ], token: bruno_token, stdin: email_cliente)
    expect(code).to eq(0)
    expect(out).to include("- [ ] Precisamos enviar o cronograma até sexta.", "- [ ] A Paula deve confirmar")
    expect(out).to include("2 dado(s) pessoal(is) mascarado(s)")

    # ---------- Parte 2 · Dev: revisar diff antes do PR ----------
    diff = File.read(Rails.root.join("exemplos/pr-busca.diff"))
    code, out, = run_cli(Orbita::DevCli, [ "revisar" ], token: carla_token, stdin: diff)
    expect(code).to eq(0)
    expect(out).to include("SQL injection", "Credencial", "debug", "modelo orbita-pro")

    # ---------- Parte 1 · Rotear entre dois modelos por custo × complexidade ----------
    office_req, dev_req = AiRequest.where(user: [ bruno, carla ]).order(:id).to_a
    expect(office_req).to have_attributes(client: "office", model: "orbita-lite")
    expect(dev_req).to have_attributes(client: "dev", model: "orbita-pro")
    expect(dev_req.complexity).to be > office_req.complexity
    expect(dev_req.cost_usd).to be > office_req.cost_usd * 10 # caro só onde vale a pena

    # ---------- Parte 1 · Desejável: mascarar CPF e e-mail antes do modelo ----------
    # Varre TUDO o que foi gravado (pedidos e auditoria): o dado original não existe no banco.
    stored = AiRequest.pluck(:prompt_masked, :response).flatten.join(" ") +
             AuditLog.pluck(:metadata).map(&:to_json).join(" ")
    expect(stored).not_to include(email, cpf, cpf.delete(".-"))
    expect(office_req.prompt_masked).to include("[EMAIL_1]", "[CPF_1]")

    # ---------- Parte 1 · Orçamento mensal por equipe, com aviso e bloqueio ----------
    acme_results = 3.times.map do
      run_cli(Orbita::DevCli, [ "revisar" ], token: diego_token, stdin: diff)
    end
    expect(acme_results.map(&:first)).to eq([ 0, 0, 2 ])           # ok, ok com aviso, bloqueado
    expect(acme_results[1][2]).to include("aviso:", "não cobre outro pedido")
    expect(acme_results[2][2]).to include("bloqueado:", "passaria do limite")
    expect(financeiro.spent_usd).to be <= financeiro.monthly_budget_usd # nunca passa do limite
    # Orçamento é POR EQUIPE: a Acme bloqueada não afeta a Vértice.
    post "/v1/requests", params: { prompt: "Qual o prazo?", task_type: "qa" }, headers: auth(bruno_token), as: :json
    expect(response).to have_http_status(:created)

    # Aviso pelo limiar (80%): Jurídico passa de 80% e é avisado uma vez só no mês.
    AiRequest.create!(tenant: vertice, team: juridico, user: bruno, prompt_masked: "(gasto anterior)",
                      model: "orbita-lite", complexity: 0.1, status: "completed", cost_usd: "8.20")
    2.times { post "/v1/requests", params: { prompt: "Qual o prazo?", task_type: "qa" }, headers: auth(bruno_token), as: :json }
    expect(json.dig("budget", "status")).to eq("warning")
    expect(AuditLog.where(team: juridico, action: "budget.warning").count).to eq(1)

    # ---------- Parte 1 · Trilha de auditoria: quem, quando, qual modelo, qual custo ----------
    AiRequest.where.not(prompt_masked: "(gasto anterior)").find_each do |req|
      log = AuditLog.find_by!(ai_request: req)
      expect(log.actor_id).to eq(req.user_id)                              # quem pediu
      expect(log.occurred_at).to be_within(5.seconds).of(req.created_at)   # quando
      expect(log.model).to eq(req.model)                                   # qual modelo
      expect(log.cost_usd).to eq(req.cost_usd)                             # qual custo
      expect(log.action).to eq(req.status == "completed" ? "request.completed" : "request.blocked")
    end
    get "/v1/audit_logs", params: { action_name: "request.blocked" }, headers: auth(diego_token)
    expect(json["data"].size).to eq(1)
    expect(json["data"].first).to include("actor_id" => diego.id, "model" => "orbita-pro", "cost_usd" => "0.000000")

    # ---------- Parte 1 · Dois clientes com dados isolados ----------
    vertice_ids = AiRequest.where(tenant: vertice).ids
    acme_ids = AiRequest.where(tenant: acme).ids
    acme_ids.each do |id|
      get "/v1/requests/#{id}", headers: auth(ana_token)
      expect(response).to have_http_status(:not_found)
    end
    vertice_ids.each do |id|
      get "/v1/requests/#{id}", headers: auth(diego_token)
      expect(response).to have_http_status(:not_found)
    end
    get "/v1/audit_logs", params: { per_page: 100 }, headers: auth(ana_token)
    expect(json["data"].map { _1["tenant_id"] }.uniq).to eq([ vertice.id ])
    get "/v1/audit_logs", params: { per_page: 100 }, headers: auth(diego_token)
    expect(json["data"].map { _1["tenant_id"] }.uniq).to eq([ acme.id ])
    # Dentro do tenant: member não vê o pedido do colega; admin vê.
    get "/v1/requests/#{dev_req.id}", headers: auth(bruno_token)
    expect(response).to have_http_status(:not_found)
    get "/v1/requests/#{dev_req.id}", headers: auth(ana_token)
    expect(response).to have_http_status(:ok)
    expect(carla.ai_requests.count).to eq(1)
  end
end
