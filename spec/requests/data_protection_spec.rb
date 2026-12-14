require "rails_helper"

# Revisão de segurança (SDD §15): conteúdo de cliente não vaza por log, e dados de demo não entram em produção.
RSpec.describe "Proteção de dados", type: :request do
  let(:team) { create_team(tenant: create_tenant) }
  let(:token) { create_user(team:).last }
  let(:pii_prompt) { "Cliente Carlos (carlos@cliente.com.br, CPF 529.982.247-25) pediu o prazo do contrato." }

  it "o texto do pedido chega ao log filtrado (antes do mascaramento ele ainda tem PII)" do
    post "/v1/requests", params: { prompt: pii_prompt, task_type: "qa" }, headers: auth(token), as: :json

    expect(response).to have_http_status(:created)
    logged = request.filtered_parameters.to_s
    expect(logged).not_to include("529.982.247-25")
    expect(logged).not_to include("carlos@cliente.com.br")
    expect(request.filtered_parameters["prompt"]).to eq("[FILTERED]")
  end

  it "resposta e motivo também são filtrados" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    expect(filter.filter("response" => "x", "reason" => "y")).to eq("response" => "[FILTERED]", "reason" => "[FILTERED]")
  end

  it "o seed de demonstração se recusa a rodar em produção" do
    allow(Rails.env).to receive(:production?).and_return(true)
    expect { load Rails.root.join("db/seeds.rb") }.to raise_error(SystemExit).and output(/não rodam em produção/).to_stderr
    expect(User.find_by_token("vertice-ana-token")).to be_nil
  end

  it "regex tem limite de tempo, e o pior texto de cliente passa rápido por roteador e PII" do
    expect(Regexp.timeout).to eq(1.0)
    hostile = ("a@" * 5_000) + ("1." * 2_500) + ("```" * 500)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    PiiMasker.call(hostile)
    Router.complexity(hostile, "general")
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1.0
  end
end
