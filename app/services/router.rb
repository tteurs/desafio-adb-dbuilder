# Regra de custo × complexidade (SDD §8.2). Pontuação 0..1 a partir de sinais simples e explicáveis.
class Router
  Decision = Data.define(:model, :tier, :complexity, :reason, :llm_model) do
    def allowed? = !llm_model.nil?
  end

  THRESHOLD = 0.50
  KEEP_PRO_ON_WARNING = 0.75
  TASK_WEIGHTS = {
    "code_review" => 0.40, "code_explain" => 0.20, "qa" => 0.10, "summarize" => 0.05, "general" => 0.10
  }.freeze
  # Peso das palavras de raciocínio depende de QUEM escreveu o texto: em pergunta (qa/general) elas são
  # o próprio pedido do usuário; em resumo/revisão/explicação fazem parte do conteúdo de outra pessoa
  # ("o relatório está em análise") e não indicam que a tarefa é difícil.
  REASONING_WEIGHT_ASK = 0.40
  REASONING_WEIGHT_CONTENT = 0.15
  ASK_TASKS = %w[qa general].freeze
  REASONING_WORDS = [ "analise", "compare", "arquitetura", "por que", "trade-off", "refatore", "estrategia" ].freeze
  # Palavra inteira (com variações comuns): "por que" NÃO pode casar com "por questões" (achado dos evals).
  REASONING_PATTERN = /\b(?:analis(?:e|es|ar)|compar(?:e|ar|acao|acoes)|arquitetura|por que|trade-offs?|refator(?:e|ar)|estrategias?)\b/
  CODE_PATTERN = /```|^diff --git|^@@ |^[+-]{3} /

  def self.call(...) = new.call(...)

  def self.complexity(prompt, task_type)
    size = [ TokenCounter.estimate(prompt) / 1500.0, 1.0 ].min * 0.4
    task = TASK_WEIGHTS.fetch(task_type, TASK_WEIGHTS["general"])
    code = prompt.match?(CODE_PATTERN) ? 0.15 : 0.0
    plain = prompt.downcase.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "")
    weight = ASK_TASKS.include?(task_type) ? REASONING_WEIGHT_ASK : REASONING_WEIGHT_CONTENT
    reasoning = plain.match?(REASONING_PATTERN) ? weight : 0.0
    (size + task + code + reasoning).round(3)
  end

  # `models`: os modelos que este usuário pode usar (ModelAccess). O roteador decide o NÍVEL pela
  # complexidade e escolhe o mais barato permitido daquele nível; sem nenhum no nível, usa o outro (SDD §14.3).
  def call(prompt:, task_type:, budget_status:, models: LlmModel.routable.to_a)
    score = self.class.complexity(prompt, task_type)
    tier, reason =
      if score < THRESHOLD then [ "lite", "complexity<#{THRESHOLD}" ]
      elsif budget_status == "warning" && score < KEEP_PRO_ON_WARNING then [ "lite", "budget_warning:complexity<#{KEEP_PRO_ON_WARNING}" ]
      else [ "pro", "complexity>=#{THRESHOLD}" ]
      end

    pick = pick(models, tier)
    if pick.nil? && (pick = pick(models, tier == "pro" ? "lite" : "pro"))
      reason = "#{reason};policy_fallback"
    end
    Decision.new(model: pick&.key, tier:, complexity: score, reason:, llm_model: pick)
  end

  private

  def pick(models, tier)
    models.select { |m| m.tier == tier && m.routable? }
          .min_by { |m| [ m.price_out_per_1k, m.price_in_per_1k, m.key ] }
  end
end
