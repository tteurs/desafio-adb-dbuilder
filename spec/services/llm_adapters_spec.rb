require "rails_helper"

RSpec.describe LlmAdapters do
  it "calcula custo por tokens de entrada e saída" do
    lite = described_class.fetch("orbita-lite")
    expect(lite.cost_usd(1000, 1000)).to eq(BigDecimal("0.002"))
    pro = described_class.fetch("orbita-pro")
    expect(pro.cost_usd(1000, 1000)).to eq(BigDecimal("0.04"))
  end

  it "é determinístico" do
    pro = described_class.fetch("orbita-pro")
    a = pro.complete(prompt: "Resuma. Uma frase. Precisa enviar até sexta.", task_type: "summarize")
    b = pro.complete(prompt: "Resuma. Uma frase. Precisa enviar até sexta.", task_type: "summarize")
    expect(a).to eq(b)
  end

  it "o lite também lista ações e prazos no resumo (achado dos evals)" do
    prompt = "Resuma. O escopo foi aprovado. Precisamos enviar o cronograma até sexta."
    text = described_class.fetch("orbita-lite").complete(prompt:, task_type: "summarize").text
    expect(text).to include("- [ ] Precisamos enviar o cronograma até sexta.")
  end

  it "o lite não inventa lista de ações quando não há ação" do
    text = described_class.fetch("orbita-lite").complete(prompt: "Resuma. O dia foi tranquilo.", task_type: "summarize").text
    expect(text).not_to include("Ações")
  end

  it "o lite explica a primeira linha de código, não o comentário (achado no teste ponta a ponta)" do
    prompt = "Explique este código.\n```ruby\n# conta tokens\nmodule TokenCounter\nend\n```"
    text = described_class.fetch("orbita-lite").complete(prompt:, task_type: "code_explain").text
    expect(text).to include("`module TokenCounter`")
  end

  it "o pro aponta problemas conhecidos num diff" do
    diff = "diff --git a/x b/x\n+ puts user\n+ password = \"123\"\n"
    text = described_class.fetch("orbita-pro").complete(prompt: diff, task_type: "code_review").text
    expect(text).to include("debug", "Credencial")
  end

  it "o pro detecta SQL com interpolação mesmo com aspas simples dentro da string (achado dos evals)" do
    diff = "diff --git a/x b/x\n+ User.where(\"name = '\#{params[:q]}'\")\n"
    text = described_class.fetch("orbita-pro").complete(prompt: diff, task_type: "code_review").text
    expect(text).to include("SQL injection")
  end

  it "o adapter usa nome e preço do catálogo, não os de fábrica" do
    model = LlmModel.new(key: "pro-x", adapter: "orbita_pro", tier: "pro", price_in_per_1k: "0.001", price_out_per_1k: "0.002")
    adapter = described_class.for(model)
    expect(adapter.name).to eq("pro-x")
    expect(adapter.cost_usd(1000, 1000)).to eq(BigDecimal("0.003"))
  end
end
