require "rails_helper"

RSpec.describe Router do
  def route(prompt, task_type: "general", budget_status: "ok")
    described_class.call(prompt:, task_type:, budget_status:)
  end

  it "manda pedido simples para o modelo barato" do
    d = route("Qual o horário da reunião?", task_type: "qa")
    expect(d.model).to eq("orbita-lite")
    expect(d.complexity).to be < 0.5
  end

  it "manda revisão de diff com raciocínio para o modelo caro" do
    d = route("Analise este diff:\n```\n+ x = 1\n```", task_type: "code_review")
    expect(d.complexity).to be >= 0.5
    expect(d.model).to eq("orbita-pro")
  end

  it "manda até diff curto e sem palavras de raciocínio para o modelo caro (achado dos evals)" do
    d = route("Revise este diff.\n```\ndiff --git a/x b/x\n+ x = 1\n```", task_type: "code_review")
    expect(d.model).to eq("orbita-pro")
  end

  it "pergunta que pede comparação/raciocínio vai para o modelo caro (achado dos evals)" do
    d = route("Compare as duas propostas e explique por que uma é melhor.", task_type: "qa")
    expect(d.model).to eq("orbita-pro")
  end

  it "palavra de raciocínio DENTRO do texto a resumir não encarece o resumo" do
    d = route("Resuma. O contrato segue em análise pelo jurídico e a estratégia será definida depois.", task_type: "summarize")
    expect(d.model).to eq("orbita-lite")
  end

  it "casa palavra inteira: 'por questões' não é 'por que', 'comparecer' não é 'comparar'" do
    # be_within: o tamanho do texto também pesa um pouco na nota; o que importa é não somar o peso de raciocínio (0,40).
    expect(Router.complexity("cancelou por questões de preço", "qa")).to be_within(0.01).of(Router.complexity("cancelou de preço", "qa"))
    expect(Router.complexity("vou comparecer", "qa")).to be_within(0.01).of(Router.complexity("vou lá", "qa"))
    expect(Router.complexity("por que caiu?", "qa")).to be > Router.complexity("quando caiu?", "qa")
    expect(Router.complexity("vamos comparar", "qa")).to be > Router.complexity("vamos ver", "qa")
  end

  it "pergunta simples continua no modelo barato" do
    expect(route("Qual o horário do RH?", task_type: "qa").model).to eq("orbita-lite")
  end

  it "reconhece palavra de raciocínio com ou sem acento" do
    expect(Router.complexity("faça uma análise", "general")).to eq(Router.complexity("faça uma analise", "general"))
  end

  it "degrada para o barato quando o orçamento está em aviso e a complexidade não é alta" do
    prompt = "Analise este diff:\n```\n+ x = 1\n```"
    d = route(prompt, task_type: "code_review", budget_status: "warning")
    expect(d.model).to eq("orbita-lite")
    expect(d.reason).to start_with("budget_warning")
  end

  it "mantém o caro em aviso quando a complexidade é muito alta" do
    prompt = "Analise a arquitetura deste diff:\n```\n#{'+ linha de código\n' * 400}```"
    d = route(prompt, task_type: "code_review", budget_status: "warning")
    expect(d.complexity).to be >= 0.75
    expect(d.model).to eq("orbita-pro")
  end
end
