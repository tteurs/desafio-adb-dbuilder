require "rails_helper"

RSpec.describe "GET /v1/audit_logs e /v1/budget", type: :request do
  def json = JSON.parse(response.body) # sem memorizar: vários requests por exemplo
  let(:tenant_a) { create_tenant }
  let(:team_a) { create_team(tenant: tenant_a) }
  let!(:admin_a) { create_user(team: team_a, role: "admin") }
  let!(:member_a) { create_user(team: team_a) }
  let(:tenant_b) { create_tenant }
  let!(:admin_b) { create_user(team: create_team(tenant: tenant_b), role: "admin") }

  before do
    [ admin_a, member_a, admin_b ].each do |(_u, tok)|
      post "/v1/requests", params: { prompt: "Qual o prazo?", task_type: "qa" }, headers: auth(tok), as: :json
    end
  end

  it "admin vê toda a auditoria do próprio tenant e nada do outro" do
    get "/v1/audit_logs", headers: auth(admin_a[1])
    expect(json["data"].map { _1["tenant_id"] }.uniq).to eq([ tenant_a.id ])
    expect(json["data"].size).to eq(2)
  end

  it "member só vê eventos em que é o ator" do
    get "/v1/audit_logs", headers: auth(member_a[1])
    expect(json["data"].map { _1["actor_id"] }).to eq([ member_a[0].id ])
  end

  it "filtra por ação e período" do
    get "/v1/audit_logs", params: { action_name: "request.blocked" }, headers: auth(admin_a[1])
    expect(json["data"]).to be_empty
    get "/v1/audit_logs", params: { from: 1.hour.from_now.iso8601 }, headers: auth(admin_a[1])
    expect(json["data"]).to be_empty
    get "/v1/audit_logs", params: { from: "ontem" }, headers: auth(admin_a[1])
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "audit_logs é append-only" do
    log = AuditLog.first
    expect { log.update!(cost_usd: 0) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { log.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it "mostra a situação do orçamento da equipe" do
    get "/v1/budget", headers: auth(member_a[1])
    expect(json).to include("team" => team_a.name, "limit_usd" => "10.000000", "status" => "ok")
    expect(json["month"]).to eq(Time.current.utc.strftime("%Y-%m"))
  end
end
