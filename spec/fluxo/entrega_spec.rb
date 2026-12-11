require "rails_helper"
require "open3"

# Confere a lista "O que entregar" do enunciado (DESAFIO.md) contra o repositório.
RSpec.describe "Entregáveis do desafio" do
  def doc(path) = Rails.root.join(path).read
  def mermaid_count(text) = text.scan("```mermaid").size

  def git(*args)
    out, status = Open3.capture2("git", "-C", Rails.root.to_s, *args)
    status.success? ? out : nil
  end

  it "especificação escrita antes do código (SDD)" do
    expect(doc("docs/SDD.md")).to include("Especificação escrita **antes do código**", "Contratos da API", "Registro de mudanças")
    history = git("rev-list", "--reverse", "HEAD")
    skip "sem histórico git (entrega sem .git)" unless history
    first = ->(path) { git("log", "--reverse", "--diff-filter=A", "--format=%H", "--", path).lines.first&.strip }
    order = history.lines.map(&:strip)
    expect(order.index(first.("docs/SDD.md"))).to be < order.index(first.("app"))
  end

  it "código com testes automatizados e evals" do
    expect(Dir[Rails.root.join("spec/**/*_spec.rb")].size).to be >= 15
    cases = YAML.safe_load_file(Rails.root.join("evals/cases.yml"))
    expect(cases["cases"].size).to be >= 10
    expect(cases["min_score"]).to eq(1.0) # 100%: qualquer caso falhando quebra a suíte
  end

  it "fluxos e protótipos do Office e do Dev, com nota de uma linha" do
    text = doc("docs/PROTOTIPOS.md")
    expect(mermaid_count(text)).to be >= 2
    expect(text).to include("Por que esse e não outro", "**Office**", "**Dev**")
    %w[bin/orbita-office bin/orbita-dev].each { |bin| expect(File.executable?(Rails.root.join(bin))).to be(true), bin }
  end

  it "documento de arquitetura com desenho, compartilhado × específico, decisões, MVA e 1→20 clientes" do
    text = doc("docs/ARQUITETURA.md")
    expect(mermaid_count(text)).to be >= 1
    expect(text).to include("Identidade", "Clientes", "Gateway", "Observabilidade", "Avaliação de qualidade")
    expect(text).to include("O que é compartilhado e o que é específico", "o que troquei", "MVA", "1 para 20 clientes", "Sinal")
  end

  it "roadmap de 12 meses em fases, com o que fica de fora e o que muda a ordem" do
    text = doc("docs/ROADMAP.md")
    (1..4).each { |n| expect(text).to include("## Fase #{n}") }
    expect(text).to include("Fica de fora", "O que faria mudar a ordem")
  end

  it "registro de uso de IA, incluindo o que precisou corrigir" do
    expect(doc("docs/USO-DE-IA.md")).to include("Claude", "corrig")
  end

  it "instruções para rodar e o que ficou de fora (entrega parcial documentada)" do
    expect(doc("README.md")).to include("bin/setup", "bundle exec rspec", "bin/rails evals:run", "O que ficou de fora")
  end
end
