require "rails_helper"

# Login do backoffice (SDD §14.6): chave + MFA, sessão curta, sem reuso de código, limite de tentativas.
RSpec.describe "Backoffice: login com MFA", type: :request do
  let!(:provisioned) { Operator.provision!(name: "Olivia", email: "olivia@orbita.dev", role: "ops") }
  let(:operator) { provisioned[0] }
  let(:key) { provisioned[1] }
  let(:secret) { provisioned[2] }

  def login(otp: Totp.code(secret), with_key: key)
    post "/platform/v1/sessions", params: { otp: }, headers: auth(with_key), as: :json
  end

  def json = response.parsed_body

  it "chave + código certo: sessão de 30 min que abre o backoffice" do
    login
    expect(response).to have_http_status(:created)
    expect(json["token"]).to start_with("ops_")
    expect(Time.iso8601(json["expires_at"])).to be_within(5.seconds).of(30.minutes.from_now)

    get "/platform/v1/session", headers: auth(json["token"])
    expect(response).to have_http_status(:ok)
    expect(PlatformAuditLog.pluck(:action)).to include("platform.session.created")
  end

  it "sem código MFA, ou com código errado, não entra (e a mensagem não diz o que errou)" do
    login(otp: nil)
    first = response.body
    expect(response).to have_http_status(:unauthorized)
    login(otp: "000000")
    expect(response).to have_http_status(:unauthorized)
    login(with_key: "opk_errada")
    expect(response.body).to eq(first)
    expect(PlatformAuditLog.where(action: "platform.session.failed").count).to eq(2)
  end

  it "o mesmo código MFA não abre duas sessões" do
    code = Totp.code(secret)
    login(otp: code)
    expect(response).to have_http_status(:created)
    login(otp: code)
    expect(response).to have_http_status(:unauthorized)
  end

  it "a chave sozinha não abre o backoffice (precisa da sessão)" do
    get "/platform/v1/session", headers: auth(key)
    expect(response).to have_http_status(:unauthorized)
  end

  it "sessão expira em 30 min e logout revoga" do
    login
    token = json["token"]
    travel 31.minutes do
      get "/platform/v1/session", headers: auth(token)
      expect(response).to have_http_status(:unauthorized)
    end

    login(otp: Totp.code(secret, at: 30.seconds.from_now)) # próximo passo: o anterior já foi usado
    token2 = json["token"]
    delete "/platform/v1/session", headers: auth(token2)
    expect(response).to have_http_status(:no_content)
    get "/platform/v1/session", headers: auth(token2)
    expect(response).to have_http_status(:unauthorized)
  end

  it "operador desativado perde a sessão aberta na hora" do
    login
    token = json["token"]
    operator.update!(disabled_at: Time.current)
    get "/platform/v1/session", headers: auth(token)
    expect(response).to have_http_status(:unauthorized)
  end

  it "limite de 5 tentativas por minuto por IP" do
    5.times { login(otp: "000000") }
    login
    expect(response).to have_http_status(:too_many_requests)
  end

  describe "tokens de um mundo não abrem o outro" do
    it "token de usuário de tenant (mesmo admin) não abre o backoffice" do
      _, token = create_user(team: create_team(tenant: create_tenant), role: "admin")
      get "/platform/v1/session", headers: auth(token)
      expect(response).to have_http_status(:unauthorized)
      post "/platform/v1/sessions", params: { otp: Totp.code(secret) }, headers: auth(token), as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it "token de sessão de operador não abre a API do tenant" do
      login
      get "/v1/models", headers: auth(json["token"])
      expect(response).to have_http_status(:unauthorized)
      get "/v1/admin/teams", headers: auth(json["token"])
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
