# Fotografia do orçamento de uma equipe no mês (SDD §8.4).
BudgetStatus = Data.define(:team, :spent_usd, :limit_usd) do
  def self.for(team, spent_usd: team.spent_usd)
    new(team:, spent_usd: BigDecimal(spent_usd.to_s), limit_usd: BigDecimal(team.monthly_budget_usd.to_s))
  end

  def used_pct
    return 100.0 if limit_usd.zero?
    (spent_usd / limit_usd * 100).round(1).to_f
  end

  def status
    return "blocked" if limit_usd.zero? || spent_usd >= limit_usd
    return "warning" if used_pct >= team.warn_threshold_pct
    "ok"
  end

  def would_exceed?(estimated_usd) = spent_usd + estimated_usd > limit_usd

  def as_json(*)
    { spent_usd: Money.format(spent_usd), limit_usd: Money.format(limit_usd), used_pct:, status: }
  end
end
