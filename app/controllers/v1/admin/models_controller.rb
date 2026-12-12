module V1
  module Admin
    # Modelos do plano da empresa e as restrições de cada um (SDD §14.5).
    class ModelsController < BaseController
      def index
        models = Current.tenant.llm_models.where(status: LlmModel::ROUTABLE).cheapest_first
        policies = ModelPolicy.where(tenant: Current.tenant).includes(:llm_model).group_by(&:llm_model_id)
        render json: { data: models.map { |m| m.as_api_json.merge(policies: (policies[m.id] || []).map(&:as_api_json)) } }
      end
    end
  end
end
