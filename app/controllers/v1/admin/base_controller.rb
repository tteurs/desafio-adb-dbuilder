module V1
  module Admin
    # API de administração do tenant (SDD §14.5): só admin, sempre dentro do Current.tenant.
    class BaseController < ApplicationController
      before_action :require_admin!

      rescue_from ActiveRecord::RecordInvalid do |e|
        render_error(:unprocessable_content, "invalid_request", e.record.errors.full_messages.join("; "))
      end

      private

      def require_admin!
        render_error(:forbidden, "forbidden", "Só o admin da empresa acessa a administração.") unless Current.user.admin?
      end

      # Ações administrativas entram na mesma trilha do tenant, sem segredos (SDD §14.1).
      def audit!(action, metadata = {})
        AuditLog.create!(tenant: Current.tenant, team: Current.user.team, actor: Current.user, action:, metadata:)
      end
    end
  end
end
