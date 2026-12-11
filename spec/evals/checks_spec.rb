require "rails_helper"

RSpec.describe Evals::Checks do
  def req(response: "## Resumo\n- ponto", sent: "texto", model: "orbita-pro", cost: "0.001")
    AiRequest.new(response:, prompt_masked: sent, model:, cost_usd: cost)
  end

  it "passa quando todas as verificações batem" do
    spec = { "expected_model" => "orbita-pro", "must_include" => [ "resumo" ], "max_words" => 10,
             "format" => "sections", "max_cost_usd" => 0.01 }
    expect(described_class.run(spec, req)).to eq([])
  end

  it "acusa modelo errado, termo faltando, resposta longa e custo alto" do
    spec = { "expected_model" => "orbita-lite", "must_include" => [ "prazo" ], "max_words" => 1, "max_cost_usd" => 0.0001 }
    failures = described_class.run(spec, req)
    expect(failures.size).to eq(4)
    expect(failures.join).to include("orbita-lite", "prazo", "palavras", "custo")
  end

  it "acusa PII vazando no texto enviado e na resposta" do
    spec = { "must_not_include" => [ "ana@x.com" ] }
    failures = described_class.run(spec, req(sent: "de ana@x.com", response: "ana@x.com"))
    expect(failures).to contain_exactly(a_string_including("enviado ao modelo"), a_string_including("na resposta"))
  end

  it "reconhece os formatos" do
    expect(described_class.format_ok?("list", "1. achado")).to be true
    expect(described_class.format_ok?("code_ref", "o `x = 1`")).to be true
    expect(described_class.format_ok?("checklist", "- [ ] enviar")).to be true
    expect(described_class.format_ok?("sections", "sem seção")).to be false
    expect { described_class.format_ok?("poema", "") }.to raise_error(ArgumentError)
  end
end
