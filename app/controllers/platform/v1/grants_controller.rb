module Platform
  module V1
    # Concessão de modelos ao tenant: o "plano" (SDD §14.2). Só ops.
    class GrantsController < BaseController
      before_action :require_ops!

      def update
        tenant = Tenant.find(params[:tenant_id])
        model = LlmModel.find(params[:id])
        return render_error(:unprocessable_content, "invalid_request", "Modelo desativado não pode ser concedido.") unless model.routable?

        TenantModelGrant.find_or_create_by!(tenant:, llm_model: model)
        audit!("platform.grant.added", target: tenant, model: model.key)
        render json: { tenant_id: tenant.id, models: tenant.llm_models.reload.pluck(:key) }
      end

      def destroy
        tenant = Tenant.find(params[:tenant_id])
        grant = TenantModelGrant.find_by!(tenant:, llm_model_id: params[:id])
        grant.destroy!
        audit!("platform.grant.removed", target: tenant, model: grant.llm_model.key)
        render json: { tenant_id: tenant.id, models: tenant.llm_models.reload.pluck(:key) }
      end
    end
  end
end
