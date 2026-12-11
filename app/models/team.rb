class Team < ApplicationRecord
  belongs_to :tenant
  has_many :users, dependent: :restrict_with_exception
  has_many :ai_requests, dependent: :restrict_with_exception

  validates :name, presence: true
  validates :monthly_budget_usd, numericality: { greater_than_or_equal_to: 0 }
  validates :warn_threshold_pct, numericality: { only_integer: true, in: 1..100 }

  # Gasto do mês corrente (UTC): soma dos pedidos atendidos.
  def spent_usd(at: Time.current)
    month = at.utc.all_month
    ai_requests.completed.where(created_at: month).sum(:cost_usd)
  end
end
