module Platform
  module V1
    class AuditLogsController < BaseController
      def index
        page = [ params.fetch(:page, 1).to_i, 1 ].max
        per = params.fetch(:per_page, 50).to_i.clamp(1, 100)
        scope = PlatformAuditLog.order(occurred_at: :desc, id: :desc)
        scope = scope.where(action: params[:action_name]) if params[:action_name].present?
        render json: { page:, per_page: per, data: scope.offset((page - 1) * per).limit(per).map(&:as_api_json) }
      end
    end
  end
end
