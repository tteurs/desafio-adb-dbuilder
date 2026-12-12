class Team < ApplicationRecord
  belongs_to :tenant
  has_many :users, dependent: :restrict_with_exception
  has_many :ai_requests, dependent: :restrict_with_exception

  validates :name, presence: true
  validates :monthly_budget_usd, numericality: { greater_than_or_equal_to: 0 }
  validates :warn_threshold_pct, numericality: { only_integer: true, in: 1..100 }

  def as_admin_json
    { id:, name:, monthly_budget_usd: Money.format(monthly_budget_usd), warn_threshold_pct:,
      users_count: users.size }.merge(budget: BudgetStatus.for(self).as_json)
  end

  # Gasto do mês corrente (UTC): soma dos pedidos atendidos.
  def spent_usd(at: Time.current)
    month = at.utc.all_month
    ai_requests.completed.where(created_at: month).sum(:cost_usd)
  end
end
