module Platform
  module V1
    # Acesso assistido (SDD §14.7): support e ops podem abrir; fica nas duas auditorias.
    class ImpersonationsController < BaseController
      def create
        tenant = Tenant.find(params[:tenant_id])
        imp, token = Impersonation.start!(operator: current_operator, tenant:, reason: params[:reason], minutes: params.fetch(:minutes, 15))
        meta = { impersonation_id: imp.id, reason: imp.reason, expires_at: imp.expires_at.utc.iso8601 }
        audit!("platform.impersonation.started", target: tenant, **meta)
        AuditLog.create!(tenant:, operator: current_operator, action: "platform.impersonation.started",
                         metadata: meta.merge(operator: current_operator.name))
        render status: :created, json: imp.as_api_json.merge(token:)
      end

      # Quem abriu, ou ops, encerra antes do prazo.
      def destroy
        imp = Impersonation.find(params[:id])
        unless imp.operator_id == current_operator.id || current_operator.ops?
          return render_error(:forbidden, "forbidden", "Só quem abriu, ou ops, encerra este acesso.")
        end
        imp.revoke!
        audit!("platform.impersonation.revoked", target: imp.tenant, impersonation_id: imp.id)
        AuditLog.create!(tenant: imp.tenant, operator: current_operator, action: "platform.impersonation.revoked",
                         metadata: { impersonation_id: imp.id, operator: current_operator.name })
        head :no_content
      end
    end
  end
end
