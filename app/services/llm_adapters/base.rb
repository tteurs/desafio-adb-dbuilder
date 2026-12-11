module LlmAdapters
  # Interface única dos modelos (SDD §8.3).
  class Base
    Completion = Data.define(:text, :input_tokens, :output_tokens, :latency_ms)
    MAX_OUTPUT_TOKENS = 500

    def name = raise(NotImplementedError)
    def price_in_per_1k = raise(NotImplementedError)
    def price_out_per_1k = raise(NotImplementedError)
    def latency_ms = raise(NotImplementedError)

    def complete(prompt:, task_type:)
      text = render(prompt, task_type)
      Completion.new(text:, input_tokens: TokenCounter.estimate(prompt),
                     output_tokens: [ TokenCounter.estimate(text), MAX_OUTPUT_TOKENS ].min, latency_ms:)
    end

    def cost_usd(input_tokens, output_tokens)
      (BigDecimal(input_tokens) / 1000 * BigDecimal(price_in_per_1k)) +
        (BigDecimal(output_tokens) / 1000 * BigDecimal(price_out_per_1k))
    end

    # Pior caso usado pelo BudgetGuard antes de chamar o modelo.
    def estimated_cost_usd(prompt) = cost_usd(TokenCounter.estimate(prompt), MAX_OUTPUT_TOKENS)

    private

    def render(_prompt, _task_type) = raise(NotImplementedError)
  end
end
