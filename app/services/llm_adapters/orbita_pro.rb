module LlmAdapters
  # Modelo caro: respostas estruturadas, mais detalhe (permite aos evals medir diferença de qualidade).
  class OrbitaPro < Base
    include SimulatedText

    def default_name = "orbita-pro"
    def default_price_in = "0.0100"
    def default_price_out = "0.0300"
    def latency_ms = 1200

    private

    def render(prompt, task_type)
      case task_type
      when "summarize" then summarize(prompt)
      when "code_review" then review(prompt)
      when "code_explain" then explain(prompt)
      when "qa" then "## Resposta\n#{content_sentences(prompt).last(2).join(' ')}\n\n## Raciocínio\nConsiderei o contexto completo do pedido antes de responder."
      else "## Análise\n" + content_sentences(prompt).first(3).map { |s| "- #{s}" }.join("\n")
      end
    end

    def summarize(prompt)
      points = content_sentences(prompt).first(3).map { |s| "- #{s}" }
      acts = actions(prompt).map { |s| "- [ ] #{s}" }
      out = "## Resumo\n#{points.join("\n")}"
      out += "\n\n## Ações e prazos\n#{acts.join("\n")}" if acts.any?
      out
    end

    def review(prompt)
      added, removed = diff_stats(prompt)
      found = findings(prompt)
      items = found.any? ? found.each_with_index.map { |f, i| "#{i + 1}. #{f}" } : [ "Nenhum problema encontrado pelas verificações." ]
      "## Revisão do diff\nLinhas: +#{added} / -#{removed}\n\n## Achados\n#{items.join("\n")}\n\n## Veredito\n" +
        (found.any? ? "Ajustar os achados antes de abrir o PR." : "Pode abrir o PR.")
    end

    def explain(prompt)
      lines = code_lines(prompt).first(5)
      steps = lines.map { |l| "- `#{l.strip}`" }
      "## O que o código faz\nO trecho tem #{code_lines(prompt).size} linha(s) relevantes. Linha a linha:\n#{steps.join("\n")}\n\n" \
        "## Pontos de atenção\nVerifique tratamento de erros e casos de borda."
    end
  end
end
