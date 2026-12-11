module LlmAdapters
  # Heurísticas determinísticas que os dois modelos simulados usam para montar respostas
  # a partir do próprio prompt (já mascarado). Não é IA: é um dublê previsível para testes e evals.
  module SimulatedText
    ACTION_WORDS = /\b(prazo|até|ate|enviar|envie|precisa|precisamos|deve|devem|favor|confirmar|confirme|agendar|revisar|aprovar|pagar)\b/i
    module_function

    def sentences(text)
      body = text.gsub(/```.*?```/m, " ").gsub(/\s+/, " ").strip
      body.split(/(?<=[.!?])\s+/).map(&:strip).reject(&:empty?)
    end

    # Ignora a primeira frase quando ela é a instrução ("Resuma o e-mail abaixo:").
    def content_sentences(text)
      all = sentences(text)
      all.first&.match?(/\A(resuma|resumir|resumo|explique|revise|responda)\b/i) ? all.drop(1) : all
    end

    def actions(text) = sentences(text).select { |s| s.match?(ACTION_WORDS) }

    def code_lines(text)
      fenced = text.scan(/```[a-z]*\n(.*?)```/m).flatten.join("\n")
      source = fenced.empty? ? text : fenced
      source.lines.map(&:rstrip).reject { |l| l.strip.empty? }
    end

    def diff_stats(text)
      lines = text.lines
      added = lines.count { |l| l.start_with?("+") && !l.start_with?("+++") }
      removed = lines.count { |l| l.start_with?("-") && !l.start_with?("---") }
      [ added, removed ]
    end

    FINDINGS = [
      [ /\b(puts|pp|console\.log|binding\.pry|debugger)\b/, "Saída de debug esquecida no código (`puts`/`console.log`/`debugger`)." ],
      [ /(password|senha|secret|api_key|token)\s*[:=]\s*["'][^"']+["']/i, "Credencial em texto no código; mover para variável de ambiente/cofre." ],
      [ /(where|execute|find_by_sql)\(\s*["'][^"']*#\{/, "SQL montado com interpolação: risco de SQL injection; usar parâmetros." ],
      [ /rescue\s*(=>\s*\w+)?\s*$|rescue\s+nil/, "Exceção engolida (`rescue` sem tratamento); o erro some em produção." ],
      [ /\bTODO\b|\bFIXME\b/, "TODO/FIXME entrando no PR; registrar como tarefa ou resolver." ]
    ].freeze

    def findings(text)
      added = text.lines.select { |l| l.start_with?("+") && !l.start_with?("+++") }
      scope = added.empty? ? text.lines : added
      FINDINGS.filter_map { |pattern, msg| msg if scope.any? { |l| l.match?(pattern) } }
    end
  end
end
