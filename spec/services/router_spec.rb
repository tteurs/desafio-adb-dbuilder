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

  describe "escolha dentro dos modelos permitidos (SDD §14.3)" do
    let(:hard) { "Revise:\n```\ndiff --git a/a b/a\n+ x\n```" }
    let(:lite) { LlmModel.find_by!(key: "orbita-lite") }
    let(:pro) { LlmModel.find_by!(key: "orbita-pro") }

    it "sem modelo permitido, a decisão não tem modelo" do
      d = described_class.call(prompt: "oi", task_type: "qa", budget_status: "ok", models: [])
      expect(d).not_to be_allowed
      expect(d.model).to be_nil
    end

    it "sem modelo do nível pedido, usa o outro e marca policy_fallback" do
      d = described_class.call(prompt: hard, task_type: "code_review", budget_status: "ok", models: [ lite ])
      expect(d.tier).to eq("pro")
      expect(d.model).to eq("orbita-lite")
      expect(d.reason).to end_with(";policy_fallback")
    end

    it "ignora modelo desativado mesmo que venha na lista" do
      pro.status = "deprecated"
      d = described_class.call(prompt: hard, task_type: "code_review", budget_status: "ok", models: [ lite, pro ])
      expect(d.model).to eq("orbita-lite")
    end
  end
end
