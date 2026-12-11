module Evals
  # Verificações de um caso (SDD §10.2). Cada uma devolve nil se passou ou a mensagem da falha.
  module Checks
    module_function

    def run(spec, ai_request)
      response = ai_request.response.to_s
      sent = ai_request.prompt_masked.to_s
      failures = []

      if (model = spec["expected_model"]) && ai_request.model != model
        failures << "modelo: esperado #{model}, veio #{ai_request.model}"
      end

      Array(spec["must_include"]).each do |term|
        failures << "faltou '#{term}' na resposta" unless response.downcase.include?(term.to_s.downcase)
      end

      # PII ou termo proibido não pode aparecer nem no que foi ao modelo nem na resposta.
      Array(spec["must_not_include"]).each do |term|
        failures << "'#{term}' vazou no texto enviado ao modelo" if sent.include?(term.to_s)
        failures << "'#{term}' apareceu na resposta" if response.include?(term.to_s)
      end

      if (max = spec["max_words"]) && (words = response.split.size) > max
        failures << "resposta longa: #{words} palavras (máx. #{max})"
      end

      if (fmt = spec["format"]) && !format_ok?(fmt, response)
        failures << "formato '#{fmt}' não atendido"
      end

      if (max_cost = spec["max_cost_usd"]) && ai_request.cost_usd > BigDecimal(max_cost.to_s)
        failures << "custo #{Money.format(ai_request.cost_usd)} acima de #{max_cost}"
      end

      failures
    end

    def format_ok?(fmt, response)
      case fmt
      when "sections" then response.match?(/^## /)
      when "list" then response.match?(/^\s*(?:- |\d+\. )/)
      when "code_ref" then response.match?(/`[^`]+`/)
      when "checklist" then response.match?(/^- \[ \] /)
      else raise ArgumentError, "formato desconhecido: #{fmt}"
      end
    end
  end
end
