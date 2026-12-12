module LlmAdapters
  # Modelo barato e rápido: respostas curtas, pouca estrutura.
  class OrbitaLite < Base
    include SimulatedText

    def default_name = "orbita-lite"
    def default_price_in = "0.0005"
    def default_price_out = "0.0015"
    def latency_ms = 300

    private

    def render(prompt, task_type)
      case task_type
      when "summarize"
        summary = "Resumo: " + (content_sentences(prompt).first(2).join(" ").presence || "texto sem conteúdo para resumir.")
        acts = actions(prompt)
        acts.any? ? "#{summary}\n\nAções:\n" + acts.map { |a| "- [ ] #{a}" }.join("\n") : summary
      when "code_review"
        found = findings(prompt)
        "Revisão rápida: " + (found.first || "nenhum problema óbvio encontrado.")
      when "code_explain"
        lines = code_lines(prompt)
        line = (lines.find { |l| !l.strip.match?(%r{\A(#|//|/\*|\*)}) } || lines.first).to_s.strip
        "O trecho `#{line}` é o ponto de entrada do código mostrado."
      when "qa"
        "Resposta curta: " + (content_sentences(prompt).last || prompt.strip)
      else
        "Ok. " + (content_sentences(prompt).first || prompt.strip)
      end
    end
  end
end
