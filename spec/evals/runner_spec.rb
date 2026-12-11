require "rails_helper"

RSpec.describe Evals::Runner do
  let(:suite) do
    { "min_score" => 0.5, "cases" => [
      { "name" => "passa", "prompt" => "Qual o prazo?", "task_type" => "qa", "expect" => { "expected_model" => "orbita-lite" } },
      { "name" => "falha", "prompt" => "Qual o prazo?", "task_type" => "qa", "expect" => { "expected_model" => "orbita-pro" } }
    ] }
  end

  it "roda os casos pelo pipeline real e calcula a nota" do
    report = described_class.new(suite).call
    expect(report.results.map(&:passed?)).to eq([ true, false ])
    expect(report.score).to eq(0.5)
    expect(report.passed?).to be true
  end

  it "não deixa nada no banco" do
    expect { described_class.new(suite).call }.not_to change { [ Tenant.count, AiRequest.count, AuditLog.count ] }
  end

  it "simula gasto anterior para casos de orçamento" do
    s = { "cases" => [ { "name" => "aviso", "spent_pct" => 85, "budget_usd" => "10",
                         "prompt" => "Analise este diff:\n```\n+ x = 1\n```", "task_type" => "code_review",
                         "expect" => { "expected_model" => "orbita-lite" } } ] }
    expect(described_class.new(s).call.results.first).to be_passed
  end

  it "reprova abaixo da nota mínima" do
    report = described_class.new(suite.merge("min_score" => 0.9)).call
    expect(report.passed?).to be false
  end
end
