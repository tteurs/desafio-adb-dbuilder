require "rails_helper"

RSpec.describe LlmModel do
  def build(**attrs)
    LlmModel.new({ key: "cand-#{SecureRandom.hex(2)}", display_name: "Cand", adapter: "orbita_pro", tier: "pro",
                   price_in_per_1k: "0.005", price_out_per_1k: "0.02" }.merge(attrs))
  end

  it "começa em teste" do
    expect(build.status).to eq("testing")
  end

  it "valida adapter, nível, status, chave e preço" do
    m = build(adapter: "gpt-x", tier: "mega", status: "on", key: "Com Espaço", price_in_per_1k: "-1")
    expect(m).not_to be_valid
    expect(m.errors.attribute_names).to include(:adapter, :tier, :status, :key, :price_in_per_1k)
  end

  it "chave é única" do
    expect(build(key: "orbita-lite")).not_to be_valid
  end

  it "fingerprint muda com preço, adapter ou nível, e não com o nome de exibição" do
    m = build
    base = m.fingerprint
    expect(build(key: m.key, display_name: "Outro nome").fingerprint).to eq(base)
    expect(build(price_out_per_1k: "0.03").fingerprint).not_to eq(base)
    expect(build(adapter: "orbita_lite").fingerprint).not_to eq(base)
    expect(build(tier: "lite").fingerprint).not_to eq(base)
  end

  it "modelo ativo que muda preço volta para teste (precisa passar nos evals de novo)" do
    m = build(status: "active").tap(&:save!)
    m.update!(price_out_per_1k: "0.01")
    expect(m.reload.status).to eq("testing")
  end

  it "mudar só o nome de exibição de um modelo ativo não tira de produção" do
    m = build(status: "active").tap(&:save!)
    m.update!(display_name: "Novo nome")
    expect(m.reload.status).to eq("active")
  end

  it "desativado não é roteável" do
    m = build(status: "deprecated").tap(&:save!)
    expect(m).not_to be_routable
    expect(LlmModel.routable).not_to include(m)
  end

  describe "ativação com evals como porta (SDD §14.4)" do
    def eval_run(model, passed: true, fingerprint: model.fingerprint)
      EvalRun.create!(llm_model: model, score: passed ? 1 : 0.5, min_score: 1, passed:, fingerprint:)
    end

    it "sem eval aprovado não ativa" do
      m = build.tap(&:save!)
      expect { m.activate! }.to raise_error(LlmModel::EvalRequired)
      expect(m.reload.status).to eq("testing")
    end

    it "eval reprovado não conta" do
      m = build.tap(&:save!)
      eval_run(m, passed: false)
      expect { m.activate! }.to raise_error(LlmModel::EvalRequired)
    end

    it "com eval aprovado para a configuração atual, ativa" do
      m = build.tap(&:save!)
      eval_run(m)
      m.activate!
      expect(m.reload.status).to eq("active")
    end

    it "eval aprovado antes de mudar o preço não vale mais" do
      m = build.tap(&:save!)
      eval_run(m)
      m.update!(price_out_per_1k: "0.001")
      expect { m.activate! }.to raise_error(LlmModel::EvalRequired)
    end

    it "o registro do eval é imutável" do
      run = eval_run(build.tap(&:save!))
      expect { run.update!(passed: false) }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end
  end
end
