require "rails_helper"

# Evals como porta de entrada (SDD §14.4): o candidato roda o conjunto real no lugar do modelo do mesmo nível.
RSpec.describe EvaluateModel do
  def candidate(**attrs)
    LlmModel.create!({ key: "cand-#{SecureRandom.hex(2)}", display_name: "Candidato", adapter: "orbita_pro", tier: "pro",
                       price_in_per_1k: "0.0100", price_out_per_1k: "0.0300" }.merge(attrs))
  end

  it "candidato equivalente ao pro passa com 100% e guarda o fingerprint" do
    model = candidate
    run = described_class.call(model)
    expect(run).to be_passed
    expect(run.score).to eq(1)
    expect(run.fingerprint).to eq(model.fingerprint)
    expect(run.results.map { _1["model"] }).to include(model.key)
  end

  it "candidato pro mais fraco (texto do lite) reprova: a qualidade cai" do
    run = described_class.call(candidate(adapter: "orbita_lite"))
    expect(run).not_to be_passed
    expect(run.results.flat_map { _1["failures"] }.join).to include("faltou")
  end

  it "candidato lite caro demais reprova pelo custo máximo dos casos" do
    run = described_class.call(candidate(adapter: "orbita_lite", tier: "lite", price_in_per_1k: "0.05", price_out_per_1k: "0.10"))
    expect(run).not_to be_passed
    expect(run.results.flat_map { _1["failures"] }.join).to include("custo")
  end

  it "não deixa dados dos casos no banco, só o registro do eval" do
    model = candidate
    expect { described_class.call(model) }.to change(EvalRun, :count).by(1)
      .and(not_change { [ Tenant.count, AiRequest.count, AuditLog.count, TenantModelGrant.count ] })
  end
end
