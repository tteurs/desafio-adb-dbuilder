# Orquestra um pedido ponta a ponta (SDD §7): máscara → roteamento → orçamento → modelo → auditoria.
class ProcessAiRequest
  class Invalid < StandardError; end
  class NoModelAllowed < StandardError; end

  Result = Data.define(:ai_request, :budget, :warnings) do
    def blocked? = ai_request.status == "blocked"
  end

  MAX_PROMPT = 20_000

  def self.call(...) = new(...).call

  def initialize(user:, prompt:, client: nil, task_type: nil)
    @user = user
    @prompt = prompt.to_s.dup.force_encoding(Encoding::UTF_8)
    @client = client.presence || "api"
    @task_type = task_type.presence || "general"
  end

  def call
    validate!
    masked = PiiMasker.call(@prompt)
    team = @user.team

    # Lock na linha da equipe: pedidos simultâneos da mesma equipe passam um de cada vez
    # pelo teste de saldo, então não estouram o limite juntos. (Trade-off documentado no SDD §7.)
    Team.transaction do
      team.lock!
      before = BudgetStatus.for(team)
      decision = Router.call(prompt: masked.text, task_type: @task_type, budget_status: before.status,
                             models: ModelAccess.allowed_for(@user))
      # Negar por padrão: sem modelo concedido/permitido não há pedido (SDD §14.1).
      raise NoModelAllowed, "Nenhum modelo liberado para você. Fale com o admin da sua empresa." unless decision.allowed?

      adapter = LlmAdapters.for(decision.llm_model)
      estimated = adapter.estimated_cost_usd(masked.text)

      if before.status == "blocked" || before.would_exceed?(estimated)
        block!(team, masked, decision, estimated, before)
      else
        complete!(team, masked, decision, adapter, before, estimated)
      end
    end
  end

  private

  def validate!
    errors = []
    raise Invalid, "prompt precisa ser UTF-8 válido" unless @prompt.valid_encoding?
    errors << "prompt é obrigatório" if @prompt.strip.empty?
    errors << "prompt passa de #{MAX_PROMPT} caracteres" if @prompt.length > MAX_PROMPT
    errors << "client inválido (use #{AiRequest::CLIENTS.join(', ')})" unless AiRequest::CLIENTS.include?(@client)
    errors << "task_type inválido (use #{AiRequest::TASK_TYPES.join(', ')})" unless AiRequest::TASK_TYPES.include?(@task_type)
    raise Invalid, errors.join("; ") if errors.any?
  end

  def base_attrs(team, masked, decision)
    { tenant_id: @user.tenant_id, team:, user: @user, client: @client, task_type: @task_type,
      prompt_masked: masked.text, model: decision.model, complexity: decision.complexity,
      pii_masked_count: masked.count }
  end

  def block!(team, masked, decision, estimated, before)
    req = AiRequest.create!(base_attrs(team, masked, decision).merge(status: "blocked", cost_usd: 0))
    audit!(team, "request.blocked", req, cost: 0, metadata: {
      client: @client, task_type: @task_type, estimated_cost_usd: Money.format(estimated),
      spent_usd: Money.format(before.spent_usd), limit_usd: Money.format(before.limit_usd)
    })
    message = if before.status == "blocked"
      "Orçamento mensal da equipe #{team.name} esgotado."
    else
      "Este pedido pode custar até US$ #{Money.format(estimated)} e passaria do limite da equipe #{team.name} " \
        "(restam US$ #{Money.format(before.limit_usd - before.spent_usd)})."
    end
    Result.new(ai_request: req, budget: before, warnings: [ message ])
  end

  def complete!(team, masked, decision, adapter, before, estimated)
    completion = adapter.complete(prompt: masked.text, task_type: @task_type)
    cost = adapter.cost_usd(completion.input_tokens, completion.output_tokens)

    req = AiRequest.create!(base_attrs(team, masked, decision).merge(
      status: "completed", response: completion.text, input_tokens: completion.input_tokens,
      output_tokens: completion.output_tokens, cost_usd: cost, latency_ms: completion.latency_ms
    ))
    audit!(team, "request.completed", req, cost:, metadata: {
      client: @client, task_type: @task_type, complexity: decision.complexity.to_f,
      routing_reason: decision.reason, input_tokens: completion.input_tokens,
      output_tokens: completion.output_tokens, pii_masked_count: masked.count, latency_ms: completion.latency_ms
    })

    after = BudgetStatus.for(team, spent_usd: before.spent_usd + cost)
    warnings = []
    if after.status != "ok"
      warnings << (after.status == "blocked" ?
        "Orçamento da equipe esgotado; próximos pedidos serão bloqueados." :
        "Equipe atingiu #{after.used_pct}% do orçamento mensal.")
      warn_once!(team, after)
    elsif after.would_exceed?(estimated)
      # Com orçamento pequeno, o pior caso do próximo pedido bloqueia antes de o gasto chegar ao
      # limiar de aviso. Avisa já, para o bloqueio não pegar a equipe de surpresa (achado no teste ponta a ponta).
      warnings << "Saldo restante (US$ #{Money.format(after.limit_usd - after.spent_usd)}) não cobre outro pedido como este."
    end
    Result.new(ai_request: req, budget: after, warnings:)
  end

  # budget.warning entra na auditoria só na primeira vez que a equipe cruza o limiar no mês.
  def warn_once!(team, after)
    already = AuditLog.where(team:, action: "budget.warning", occurred_at: Time.current.utc.all_month).exists?
    return if already
    audit!(team, "budget.warning", nil, cost: 0, metadata: {
      spent_usd: Money.format(after.spent_usd), limit_usd: Money.format(after.limit_usd), used_pct: after.used_pct
    })
  end

  def audit!(team, action, req, cost:, metadata:)
    AuditLog.create!(tenant_id: @user.tenant_id, team:, actor: @user, action:, ai_request: req,
                     model: req&.model, cost_usd: cost, metadata:)
  end
end
