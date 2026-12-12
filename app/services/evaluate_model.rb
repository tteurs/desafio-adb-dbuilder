# Roda os evals com o candidato no lugar do modelo do mesmo nível e guarda o resultado (SDD §14.4).
class EvaluateModel
  def self.call(...) = new(...).call

  def initialize(model, operator_id: nil, suite: Evals::Runner.load(ENV.fetch("EVALS_FILE", Evals::Runner::DEFAULT_FILE)))
    @model = model
    @operator_id = operator_id
    @suite = suite
  end

  def call
    report = Evals::Runner.new(@suite, candidate: @model).call
    EvalRun.create!(
      llm_model: @model, operator_id: @operator_id, score: report.score, min_score: report.min_score,
      passed: report.passed?, fingerprint: @model.fingerprint,
      results: report.results.map { |r| { name: r.name, model: r.model, passed: r.passed?, failures: r.failures } }
    )
  end
end
