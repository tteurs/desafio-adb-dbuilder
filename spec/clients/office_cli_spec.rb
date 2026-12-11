require "rails_helper"
require Rails.root.join("clients/orbita/office_cli")

RSpec.describe Orbita::OfficeCli do
  let(:team) { create_team(tenant: create_tenant, budget: "10.00") }
  let!(:token) { create_user(team:)[1] }
  let(:email) do
    "Oi, pessoal. O cliente (ana@cliente.com) aprovou o escopo. Precisamos enviar o cronograma até sexta."
  end

  it "resume do stdin, lista ações e mostra o rodapé de governança" do
    code, out, err = run_cli(described_class, [ "resumir" ], token:, stdin: email)
    expect(code).to eq(0)
    expect(out).to include("- [ ] Precisamos enviar o cronograma até sexta.")
    expect(out).to include("modelo orbita-lite", "custo US$", "1 dado(s) pessoal(is) mascarado(s)", "orçamento")
    expect(out).not_to include("ana@cliente.com")
    expect(err).to be_empty
    expect(AiRequest.last).to have_attributes(client: "office", task_type: "summarize")
  end

  it "lê entrada UTF-8 mesmo quando o terminal declara outra codificação (achado no teste ponta a ponta)" do
    code, out, = run_cli(described_class, [ "resumir" ], token:, stdin: email.dup.force_encoding(Encoding::US_ASCII))
    expect(code).to eq(0)
    expect(out).to include("até sexta")
  end

  it "recusa entrada que não é UTF-8" do
    code, _out, err = run_cli(described_class, [ "resumir" ], token:, stdin: "caf\xE9 com a\xE7\xFAcar".b)
    expect(code).to eq(1)
    expect(err).to include("UTF-8")
  end

  it "resume de um arquivo" do
    Tempfile.create([ "email", ".txt" ]) do |f|
      f.write(email); f.flush
      code, out, = run_cli(described_class, [ "resumir", f.path ], token:)
      expect(code).to eq(0)
      expect(out).to include("Resumo:")
    end
  end

  it "sai com 2 e explica quando o orçamento está esgotado" do
    team.update!(monthly_budget_usd: 0)
    code, out, err = run_cli(described_class, [ "resumir" ], token:, stdin: email)
    expect(code).to eq(2)
    expect(out).to be_empty
    expect(err).to include("bloqueado", "orçamento")
  end

  it "no bloqueio não mostra status 'ok' logo depois de 'bloqueado'" do
    lite = LlmAdapters.fetch("orbita-lite")
    team.update!(monthly_budget_usd: (lite.estimated_cost_usd("x" * 400) / 2).round(6))
    code, _out, err = run_cli(described_class, [ "resumir" ], token:, stdin: email)
    expect(code).to eq(2)
    expect(err).to include("passaria do limite", "% usado")
    expect(err).not_to match(/\bok\)/)
  end

  it "avisa no stderr quando a equipe passa do limiar" do
    user = User.find_by_token(token)
    AiRequest.create!(tenant: team.tenant, team:, user:, prompt_masked: "x", model: "orbita-lite",
                      complexity: 0.1, status: "completed", cost_usd: "8.5")
    code, _out, err = run_cli(described_class, [ "resumir" ], token:, stdin: email)
    expect(code).to eq(0)
    expect(err).to include("aviso:", "orçamento mensal")
  end

  it "mostra o orçamento da equipe" do
    code, out, = run_cli(described_class, [ "orcamento" ], token:)
    expect(code).to eq(0)
    expect(out).to include("Equipe #{team.name}", "0.0% usado")
  end

  it "erros de uso saem com 1 e mensagem clara" do
    expect(run_cli(described_class, [ "traduzir" ], token:)[0]).to eq(1)
    expect(run_cli(described_class, [ "resumir", "/nao/existe.txt" ], token:)[2]).to include("arquivo não encontrado")
    expect(run_cli(described_class, [ "resumir" ], token:, stdin: "  ")[2]).to include("entrada vazia")
    expect(run_cli(described_class, [ "resumir" ], token: "", stdin: email)[2]).to include("ORBITA_TOKEN")
  end

  it "token inválido sai com 3" do
    code, _out, err = run_cli(described_class, [ "orcamento" ], token: "errado")
    expect(code).to eq(3)
    expect(err).to include("unauthorized")
  end

  it "--help sai com 0" do
    code, out, = run_cli(described_class, [ "--help" ], token:)
    expect(code).to eq(0)
    expect(out).to include("orbita-office resumir")
  end
end
