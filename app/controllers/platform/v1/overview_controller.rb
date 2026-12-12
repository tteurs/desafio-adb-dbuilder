module Platform
  module V1
    # Custo e uso do mês de todos os clientes, por modelo, com alertas de orçamento (SDD §14.6).
    class OverviewController < BaseController
      def show
        month = Time.current.utc.all_month
        reqs = AiRequest.completed.where(created_at: month)
        cost = reqs.group(:tenant_id).sum(:cost_usd)
        count = reqs.group(:tenant_id).count
        by_model = reqs.group(:tenant_id, :model).sum(:cost_usd)

        tenants = Tenant.includes(:teams).order(:name).map do |t|
          alerts = t.teams.filter_map do |team|
            b = BudgetStatus.for(team)
            { team_id: team.id, team: team.name, status: b.status, used_pct: b.used_pct } if b.status != "ok"
          end
          { id: t.id, name: t.name, slug: t.slug, requests: count[t.id] || 0, cost_usd: Money.format(cost[t.id] || 0),
            by_model: by_model.select { |(tid, _), _| tid == t.id }.to_h { |(_, m), c| [ m, Money.format(c) ] }, alerts: }
        end
        render json: { month: Time.current.utc.strftime("%Y-%m"), cost_usd: Money.format(cost.values.sum), tenants: }
      end
    end
  end
end
