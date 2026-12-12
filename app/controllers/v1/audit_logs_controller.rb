module V1
  class AuditLogsController < ApplicationController
    MAX_PER_PAGE = 100

    def index
      scope = Current.tenant.audit_logs.order(occurred_at: :desc, id: :desc)
      scope = scope.where(actor: Current.user) unless admin_view?
      scope = scope.where(actor_id: params[:user_id]) if params[:user_id].present?
      scope = scope.where(team_id: params[:team_id]) if params[:team_id].present?
      scope = scope.where(action: params[:action_name]) if params[:action_name].present?
      scope = scope.where(occurred_at: parse_time(:from)..) if params[:from].present?
      scope = scope.where(occurred_at: ..parse_time(:to)) if params[:to].present?

      page = [ params.fetch(:page, 1).to_i, 1 ].max
      per = params.fetch(:per_page, 50).to_i.clamp(1, MAX_PER_PAGE)
      logs = scope.offset((page - 1) * per).limit(per)

      render json: { page:, per_page: per, data: logs.map { |l| present(l) } }
    rescue ArgumentError
      render_error(:unprocessable_content, "invalid_request", "from/to devem estar em ISO 8601.")
    end

    private

    def parse_time(key) = Time.iso8601(params[key])

    def present(log)
      { id: log.id, tenant_id: log.tenant_id, actor_id: log.actor_id, operator_id: log.operator_id, team_id: log.team_id, action: log.action,
        ai_request_id: log.ai_request_id, model: log.model, cost_usd: Money.format(log.cost_usd),
        occurred_at: log.occurred_at.utc.iso8601, metadata: log.metadata }
    end
  end
end
