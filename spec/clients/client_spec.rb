require "rails_helper"

RSpec.describe Orbita::Client do
  let(:team) { create_team(tenant: create_tenant) }
  let!(:token) { create_user(team:)[1] }
  let(:client) { described_class.new(base_url: "http://gw.test/", token:, transport: RackTransport) }

  it "cria um pedido no Gateway e devolve o JSON" do
    res = client.create_request(prompt: "Qual o prazo?", task_type: "qa", client: "office")
    expect(res).to be_ok
    expect(res.status).to eq(201)
    expect(res.body["model"]).to eq("orbita-lite")
    expect(AiRequest.last.client).to eq("office")
  end

  it "consulta o orçamento" do
    expect(client.budget.body).to include("team" => team.name, "status" => "ok")
  end

  it "expõe código e mensagem de erro" do
    res = described_class.new(base_url: "http://gw.test", token: "errado", transport: RackTransport).budget
    expect(res).not_to be_ok
    expect(res.error_code).to eq("unauthorized")
  end

  it "trata resposta que não é JSON" do
    res = described_class.new(base_url: "x", token: "t", transport: ->(*) { [ 502, "<html>" ] }).budget
    expect(res.error_code).to eq("bad_response")
  end

  describe ".from_env" do
    it "exige ORBITA_TOKEN" do
      expect { described_class.from_env({}) }.to raise_error(described_class::ConfigError, /ORBITA_TOKEN/)
    end

    it "usa localhost:3000 por padrão" do
      seen = nil
      c = described_class.from_env({ "ORBITA_TOKEN" => "t" }, transport: ->(_m, url, *) { seen = url; [ 200, "{}" ] })
      c.budget
      expect(seen).to eq("http://localhost:3000/v1/budget")
    end
  end

  it "traduz falha de conexão numa mensagem clara" do
    c = described_class.new(base_url: "http://127.0.0.1:1", token: "t")
    expect { c.budget }.to raise_error(described_class::ConnectionError, /está rodando/)
  end
end
