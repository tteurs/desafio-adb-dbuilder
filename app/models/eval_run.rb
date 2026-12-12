# Resultado dos evals de um modelo candidato (SDD §14.4). Imutável: é evidência para a ativação.
class EvalRun < ApplicationRecord
  belongs_to :llm_model

  validates :score, :min_score, :fingerprint, presence: true
  validates :passed, inclusion: { in: [ true, false ] }

  def readonly? = persisted?

  def as_api_json
    { id:, llm_model_id:, score: score.to_f, min_score: min_score.to_f, passed:, operator_id:,
      created_at: created_at.utc.iso8601, results: }
  end
end
