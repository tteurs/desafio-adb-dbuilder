module AiRequestPresenter
  def self.call(req, budget: nil, warnings: nil)
    out = {
      id: req.id, status: req.status, model: req.model, client: req.client, task_type: req.task_type,
      response: req.response, complexity: req.complexity.to_f,
      usage: { input_tokens: req.input_tokens, output_tokens: req.output_tokens, cost_usd: Money.format(req.cost_usd) },
      pii: { masked_count: req.pii_masked_count },
      created_at: req.created_at.utc.iso8601
    }
    out[:budget] = budget.as_json if budget
    out[:warnings] = warnings if warnings
    out
  end
end
