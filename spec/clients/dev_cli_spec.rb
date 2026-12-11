require "rails_helper"
require Rails.root.join("clients/orbita/dev_cli")

RSpec.describe Orbita::DevCli do
  let(:team) { create_team(tenant: create_tenant, budget: "50.00") }
  let!(:token) { create_user(team:)[1] }
  let(:bad_diff) do
    <<~DIFF
      diff --git a/app/x.rb b/app/x.rb
      +  puts params.inspect
      +  User.where("name = '\#{params[:q]}'")
    DIFF
  end

  it "revisa o diff no modelo caro e aponta os problemas" do
    code, out, = run_cli(described_class, [ "revisar" ], token:, stdin: bad_diff)
    expect(code).to eq(0)
    expect(out).to include("## Achados", "SQL injection", "debug", "modelo orbita-pro")
    expect(AiRequest.last).to have_attributes(client: "dev", task_type: "code_review", model: "orbita-pro")
  end

  it "diff limpo libera o PR" do
    code, out, = run_cli(described_class, [ "revisar" ], token:, stdin: "diff --git a/x b/x\n+  def total = 1\n")
    expect(code).to eq(0)
    expect(out).to include("Pode abrir o PR")
  end

  it "economiza com o orçamento em aviso: diff simples vai para o modelo barato" do
    user = User.find_by_token(token)
    AiRequest.create!(tenant: team.tenant, team:, user:, prompt_masked: "x", model: "orbita-lite",
                      complexity: 0.1, status: "completed", cost_usd: "42.5")
    code, out, err = run_cli(described_class, [ "revisar" ], token:, stdin: "diff --git a/x b/x\n+ x = 1\n")
    expect(code).to eq(0)
    expect(out).to include("modelo orbita-lite")
    expect(err).to include("aviso:")
  end

  it "explica o código de um arquivo citando o trecho" do
    Tempfile.create([ "fib", ".rb" ]) do |f|
      f.write("def fib(n) = n < 2 ? n : fib(n - 1) + fib(n - 2)\n"); f.flush
      code, out, = run_cli(described_class, [ "explicar", f.path ], token:)
      expect(code).to eq(0)
      expect(out).to include("`def fib(n)")
      expect(AiRequest.last.task_type).to eq("code_explain")
    end
  end

  it "explicar sem arquivo é erro de uso" do
    code, _out, err = run_cli(described_class, [ "explicar" ], token:)
    expect(code).to eq(1)
    expect(err).to include("informe o arquivo")
  end

  it "diff vazio é erro de uso" do
    expect(run_cli(described_class, [ "revisar" ], token:, stdin: "")[0]).to eq(1)
  end

  it "diff gigante: o Gateway recusa e a CLI sai com 3" do
    code, _out, err = run_cli(described_class, [ "revisar" ], token:, stdin: "+ x\n" * 6000)
    expect(code).to eq(3)
    expect(err).to include("invalid_request", "20000")
  end
end
