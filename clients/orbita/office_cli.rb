require_relative "cli"

module Orbita
  # Órbita Office: resumir e-mail/documento apontando ações e prazos.
  class OfficeCli < Cli
    private

    def commands = %w[resumir orcamento]

    def cmd_resumir
      text = read_input(@argv.shift)
      ask(prompt: "Resuma o texto abaixo e aponte ações e prazos.\n#{text}", task_type: "summarize", client_name: "office")
    end

    def help_text
      <<~TXT
        orbita-office — assistente do dia a dia sobre o Órbita Gateway

        uso:
          orbita-office resumir <arquivo>     resume e lista ações e prazos
          cat email.txt | orbita-office resumir
          orbita-office orcamento             quanto a sua equipe já gastou no mês

        ambiente: ORBITA_TOKEN (obrigatório), ORBITA_URL (padrão http://localhost:3000)
      TXT
    end
  end
end
