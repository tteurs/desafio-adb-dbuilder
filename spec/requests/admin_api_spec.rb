require "rails_helper"

# API de administração do tenant (SDD §14.5): papel, isolamento, plano, auditoria e segredos.
RSpec.describe "API de administração do tenant", type: :request do
  let(:tenant) { create_tenant }
  let(:team) { create_team(tenant:) }
  let!(:admin_pair) { create_user(team:, role: "admin") }
  let(:admin) { admin_pair.first }
  let(:h) { auth(admin_pair.last) }

  let(:other_tenant) { create_tenant }
  let(:other_team) { create_team(tenant: other_tenant) }

  def json = response.parsed_body

  describe "papel" do
    it "membro recebe 403 em todas as rotas de admin" do
      _, token = create_user(team:)
      [ [ :get, "/v1/admin/teams" ], [ :post, "/v1/admin/teams" ], [ :get, "/v1/admin/users" ],
        [ :post, "/v1/admin/users" ], [ :get, "/v1/admin/models" ], [ :post, "/v1/admin/model_policies" ] ].each do |verb, path|
        send(verb, path, headers: auth(token), as: :json)
        expect(response).to have_http_status(:forbidden), "#{verb} #{path} deu #{response.status}"
      end
    end

    it "sem token: 401" do
      get "/v1/admin/teams"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "isolamento entre tenants" do
    it "listas só trazem o próprio tenant" do
      create_user(team: other_team)
      get "/v1/admin/users", headers: h
      expect(json["data"].map { _1["id"] }).to eq([ admin.id ])
      get "/v1/admin/teams", headers: h
      expect(json["data"].map { _1["id"] }).to eq([ team.id ])
    end

    it "alterar equipe ou usuário de outro tenant: 404" do
      other_user, = create_user(team: other_team)
      patch "/v1/admin/teams/#{other_team.id}", params: { monthly_budget_usd: "999" }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)
      patch "/v1/admin/users/#{other_user.id}", params: { role: "admin" }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)
      post "/v1/admin/users/#{other_user.id}/rotate_token", headers: h
      expect(response).to have_http_status(:not_found)
      expect(other_team.reload.monthly_budget_usd).not_to eq(999)
      expect(other_user.reload.role).to eq("member")
    end

    it "não move usuário para equipe de outro tenant nem cria nela" do
      user, = create_user(team:)
      patch "/v1/admin/users/#{user.id}", params: { team_id: other_team.id }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)
      post "/v1/admin/users", params: { name: "X", email: "x@ex.com", team_id: other_team.id }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it "política para equipe ou usuário de outro tenant: 404; apagar política alheia: 404" do
      pro = llm_model("orbita-pro")
      post "/v1/admin/model_policies", params: { llm_model_id: pro.id, team_id: other_team.id, effect: "deny" }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)

      alien = ModelPolicy.create!(tenant: other_tenant, llm_model: pro, team: other_team, effect: "deny")
      delete "/v1/admin/model_policies/#{alien.id}", headers: h
      expect(response).to have_http_status(:not_found)
      expect(ModelPolicy.exists?(alien.id)).to be true
    end
  end

  describe "equipes" do
    it "cria e altera orçamento, com auditoria" do
      post "/v1/admin/teams", params: { name: "Vendas", monthly_budget_usd: "25.00" }, headers: h, as: :json
      expect(response).to have_http_status(:created)
      id = json["id"]
      patch "/v1/admin/teams/#{id}", params: { monthly_budget_usd: "30.00", warn_threshold_pct: 90 }, headers: h, as: :json
      expect(json).to include("monthly_budget_usd" => "30.000000", "warn_threshold_pct" => 90)
      expect(AuditLog.where(tenant:).pluck(:action)).to include("admin.team.created", "admin.team.updated")
    end

    it "valor inválido: 422" do
      post "/v1/admin/teams", params: { name: "", monthly_budget_usd: "-1" }, headers: h, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "usuários" do
    it "cria usuário: o token aparece uma vez, funciona, e não vai para o banco nem para a auditoria" do
      post "/v1/admin/users", params: { name: "Eva", email: "eva@ex.com", team_id: team.id }, headers: h, as: :json
      expect(response).to have_http_status(:created)
      token = json["api_token"]
      expect(token).to start_with("orb_")

      get "/v1/models", headers: auth(token)
      expect(response).to have_http_status(:ok)

      get "/v1/admin/users", headers: h
      expect(response.body).not_to include(token)
      expect(User.find(json["data"].last["id"]).api_token_digest).not_to eq(token)
      expect(AuditLog.where(tenant:).to_json).not_to include(token)
    end

    it "não aceita papel inventado nem e-mail repetido" do
      post "/v1/admin/users", params: { name: "X", email: "y@ex.com", team_id: team.id, role: "root" }, headers: h, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      post "/v1/admin/users", params: { name: "X", email: admin.email.upcase, team_id: team.id }, headers: h, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "desativado não autentica mais; reativado volta" do
      user, token = create_user(team:)
      patch "/v1/admin/users/#{user.id}", params: { disabled: true }, headers: h, as: :json
      get "/v1/models", headers: auth(token)
      expect(response).to have_http_status(:unauthorized)

      patch "/v1/admin/users/#{user.id}", params: { disabled: false }, headers: h, as: :json
      get "/v1/models", headers: auth(token)
      expect(response).to have_http_status(:ok)
    end

    it "trocar o token invalida o antigo" do
      user, old = create_user(team:)
      post "/v1/admin/users/#{user.id}/rotate_token", headers: h
      new_token = json["api_token"]
      get "/v1/models", headers: auth(old)
      expect(response).to have_http_status(:unauthorized)
      get "/v1/models", headers: auth(new_token)
      expect(response).to have_http_status(:ok)
      expect(AuditLog.last.action).to eq("admin.user.token_rotated")
    end

    it "admin não desativa a si mesmo nem rebaixa o último admin" do
      patch "/v1/admin/users/#{admin.id}", params: { disabled: true }, headers: h, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      patch "/v1/admin/users/#{admin.id}", params: { role: "member" }, headers: h, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(admin.reload).to be_admin
    end

    it "com outro admin ativo, rebaixar é permitido" do
      create_user(team:, role: "admin")
      patch "/v1/admin/users/#{admin.id}", params: { role: "member" }, headers: h, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe "modelos e políticas" do
    let(:pro) { llm_model("orbita-pro") }

    it "lista os modelos do plano com as políticas" do
      ModelPolicy.create!(tenant:, llm_model: pro, team:, effect: "deny")
      get "/v1/admin/models", headers: h
      pro_row = json["data"].find { _1["key"] == "orbita-pro" }
      expect(pro_row["policies"].first).to include("scope" => "team", "effect" => "deny")
    end

    it "o cliente não amplia além do plano: modelo não concedido é 404, igual a inexistente (não revela o catálogo)" do
      outside = LlmModel.create!(key: "fora", display_name: "Fora", adapter: "orbita_pro", tier: "pro",
                                 price_in_per_1k: "0.001", price_out_per_1k: "0.001", status: "active")
      post "/v1/admin/model_policies", params: { llm_model_id: outside.id, team_id: team.id, effect: "allow" }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)
      outside_body = response.body

      post "/v1/admin/model_policies", params: { llm_model_id: 0, team_id: team.id, effect: "allow" }, headers: h, as: :json
      expect(response).to have_http_status(:not_found)
      expect(response.body).to eq(outside_body)
      expect(ModelPolicy.where(llm_model: outside)).to be_empty
    end

    it "nega o pro para a equipe, o pedido vai para o lite, e a remoção da política devolve o pro" do
      member, token = create_user(team:)
      post "/v1/admin/model_policies", params: { llm_model_id: pro.id, team_id: team.id, effect: "deny" }, headers: h, as: :json
      expect(response).to have_http_status(:created)
      policy_id = json["id"]
      expect(ModelAccess.allowed_for(member).map(&:key)).to eq(%w[orbita-lite])

      delete "/v1/admin/model_policies/#{policy_id}", headers: h
      expect(response).to have_http_status(:no_content)
      expect(ModelAccess.allowed_for(member).map(&:key)).to eq(%w[orbita-lite orbita-pro])
      expect(AuditLog.where(tenant:).pluck(:action)).to include("admin.policy.created", "admin.policy.deleted")
      expect(token).to be_present
    end
  end
end
