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
