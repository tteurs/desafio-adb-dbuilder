module V1
  module Admin
    class ModelPoliciesController < BaseController
      def index
        render json: { data: ModelPolicy.where(tenant: Current.tenant).includes(:llm_model).order(:id).map(&:as_api_json) }
      end

      # Equipe e usuário buscados dentro do tenant (404 se forem de outro); o modelo precisa estar no plano (422).
      def create
        policy = ModelPolicy.new(tenant: Current.tenant, effect: params[:effect], llm_model: LlmModel.find(params.require(:llm_model_id)))
        policy.team = Current.tenant.teams.find(params[:team_id]) if params[:team_id].present?
        policy.user = Current.tenant.users.find(params[:user_id]) if params[:user_id].present?
        policy.save!
        audit!("admin.policy.created", policy_id: policy.id, model: policy.llm_model.key, scope: policy.scope_type,
                                       team_id: policy.team_id, user_id: policy.user_id, effect: policy.effect)
        render status: :created, json: policy.as_api_json
      end

      def destroy
        policy = ModelPolicy.where(tenant: Current.tenant).find(params[:id])
        policy.destroy!
        audit!("admin.policy.deleted", policy_id: policy.id, model: policy.llm_model.key, effect: policy.effect)
        head :no_content
      end
    end
  end
end
