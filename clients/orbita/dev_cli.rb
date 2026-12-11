require_relative "cli"

module Orbita
  # Órbita Dev: revisão do diff antes de abrir o PR, e explicação de código.
  class DevCli < Cli
    private

    def commands = %w[revisar explicar orcamento]

    def cmd_revisar
      diff = read_input(@argv.shift)
      ask(prompt: "Revise este diff antes do PR.\n```\n#{diff}\n```", task_type: "code_review", client_name: "dev")
    end

    def cmd_explicar
      path = @argv.shift
      raise InputError, "informe o arquivo: orbita-dev explicar <arquivo>" if path.nil?
      code = read_input(path)
      lang = File.extname(path).delete(".")
      ask(prompt: "Explique este código.\n```#{lang}\n#{code}\n```", task_type: "code_explain", client_name: "dev")
    end

    def help_text
      <<~TXT
        orbita-dev — assistente de desenvolvimento sobre o Órbita Gateway

        uso:
          git diff main | orbita-dev revisar   revisa o diff antes de abrir o PR
          orbita-dev revisar <arquivo.diff>
          orbita-dev explicar <arquivo>        explica o código do arquivo
          orbita-dev orcamento                 quanto a sua equipe já gastou no mês

        ambiente: ORBITA_TOKEN (obrigatório), ORBITA_URL (padrão http://localhost:3000)
      TXT
    end
  end
end
