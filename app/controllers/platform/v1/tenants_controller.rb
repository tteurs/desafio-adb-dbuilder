module Platform
  module V1
    class TenantsController < BaseController
      before_action :require_ops!, only: :create

      def index
        render json: { data: Tenant.order(:name).map { |t| summary(t) } }
      end

      def show
        tenant = Tenant.find(params[:id])
        render json: summary(tenant).merge(
          teams: tenant.teams.order(:name).map { |t| { id: t.id, name: t.name }.merge(BudgetStatus.for(t).as_json) },
          models: tenant.llm_models.order(:tier, :key).map(&:as_api_json)
        )
      end

      # Cria o cliente com a primeira equipe, o primeiro admin (token mostrado uma vez) e o plano de modelos.
      def create
        token = User.generate_token
        tenant = nil
        Tenant.transaction do
          tenant = Tenant.create!(params.permit(:name, :slug))
          team = tenant.teams.create!(params.require(:team).permit(:name, :monthly_budget_usd))
          tenant.users.create!(params.require(:admin).permit(:name, :email).merge(team:, role: "admin", api_token: token))
          LlmModel.routable.where(id: Array(params[:model_ids])).find_each { |m| tenant.tenant_model_grants.create!(llm_model: m) }
        end
        audit!("platform.tenant.created", target: tenant, models: tenant.llm_models.pluck(:key))
        render status: :created, json: summary(tenant).merge(admin_api_token: token)
      rescue ActionController::ParameterMissing => e
        render_error(:unprocessable_content, "invalid_request", e.message)
      end

      private

      def summary(t)
        { id: t.id, name: t.name, slug: t.slug, teams_count: t.teams.count, users_count: t.users.count,
          models: t.llm_models.pluck(:key) }
      end
    end
  end
end
