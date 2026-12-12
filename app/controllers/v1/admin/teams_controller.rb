module V1
  module Admin
    class TeamsController < BaseController
      def index
        render json: { data: Current.tenant.teams.includes(:users).order(:name).map(&:as_admin_json) }
      end

      def create
        team = Current.tenant.teams.create!(team_params)
        audit!("admin.team.created", team_id: team.id, name: team.name, monthly_budget_usd: Money.format(team.monthly_budget_usd))
        render status: :created, json: team.as_admin_json
      end

      def update
        team = Current.tenant.teams.find(params[:id])
        team.update!(team_params)
        audit!("admin.team.updated", team_id: team.id, changes: team.saved_changes.except("updated_at").transform_values { |v| v.map(&:to_s) })
        render json: team.as_admin_json
      end

      private

      def team_params = params.permit(:name, :monthly_budget_usd, :warn_threshold_pct)
    end
  end
end
