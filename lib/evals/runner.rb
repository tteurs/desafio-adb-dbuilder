require "yaml"

module Evals
  # Roda cada caso pelo MESMO caminho de produção (ProcessAiRequest), dentro de uma transação
  # desfeita no fim: nada fica no banco. Cada caso ganha a própria equipe, para o orçamento de
  # um não influenciar o roteamento do outro.
  class Runner
    CaseResult = Data.define(:name, :model, :cost_usd, :failures) do
      def passed? = failures.empty?
    end
    Report = Data.define(:results, :min_score) do
      def score = results.empty? ? 0.0 : results.count(&:passed?).fdiv(results.size)
      def passed? = score >= min_score
    end

    DEFAULT_FILE = Rails.root.join("evals/cases.yml")

    def self.load(path = DEFAULT_FILE) = YAML.safe_load_file(path)

    # candidate: um LlmModel que entra no lugar dos modelos ativos do mesmo nível (SDD §14.4).
    def initialize(suite, candidate: nil)
      @cases = suite.fetch("cases")
      @min_score = suite.fetch("min_score", 0.9).to_f
      @candidate = candidate
    end

    def call
      results = []
      # requires_new: savepoint próprio, para o rollback valer mesmo dentro de outra transação.
      ActiveRecord::Base.transaction(requires_new: true) do
        tenant = Tenant.create!(name: "Evals", slug: "evals-#{SecureRandom.hex(4)}")
        grant_models!(tenant)
        @cases.each { |c| results << run_case(tenant, c) }
        raise ActiveRecord::Rollback
      end
      Report.new(results:, min_score: @min_score)
    end

    private

    def run_case(tenant, spec)
      team = tenant.teams.create!(name: spec.fetch("name"), monthly_budget_usd: spec.fetch("budget_usd", "100"))
      user = tenant.users.create!(team:, name: "eval", email: "#{SecureRandom.hex(4)}@evals.local",
                                  api_token: SecureRandom.hex(16))
      preset_spend(tenant, team, user, spec["spent_pct"]) if spec["spent_pct"]

      result = ProcessAiRequest.call(user:, prompt: spec.fetch("prompt"),
                                     client: spec["client"], task_type: spec["task_type"])
      req = result.ai_request
      CaseResult.new(name: spec["name"], model: req.model, cost_usd: req.cost_usd, failures: check(spec.fetch("expect", {}), req))
    end

    def grant_models!(tenant)
      models = LlmModel.where(status: "active")
      models = models.where.not(tier: @candidate.tier).to_a + [ @candidate ] if @candidate
      models.each { |m| tenant.tenant_model_grants.create!(llm_model: m) }
    end

    # Com candidato, o modelo esperado é comparado pelo NÍVEL: "orbita-pro" esperado aceita o candidato pro.
    def check(expect, req)
      return Checks.run(expect, req) unless @candidate && expect["expected_model"]

      wanted = LlmModel.find_by(key: expect["expected_model"])&.tier
      got = LlmModel.find_by(key: req.model)&.tier
      tier_failure = wanted == got ? [] : [ "nível: esperado #{wanted}, veio #{got} (#{req.model})" ]
      tier_failure + Checks.run(expect.except("expected_model"), req)
    end

    # Simula equipe que já gastou X% do mês (para casos de degradação por orçamento).
    def preset_spend(tenant, team, user, pct)
      AiRequest.create!(tenant:, team:, user:, prompt_masked: "(gasto anterior)", model: "orbita-lite",
                        complexity: 0, status: "completed", cost_usd: team.monthly_budget_usd * pct / 100)
    end
  end
end
