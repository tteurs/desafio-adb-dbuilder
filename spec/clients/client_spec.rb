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

  it "remove caracteres de controle da resposta antes de chegar ao terminal (sequência ANSI injetada)" do
    evil = { "response" => "ok\e]0;pwned\a\e[2J\rlinha\n\tfim", "warnings" => [ "a\e[31mb" ] }
    res = described_class.new(base_url: "x", token: "t", transport: ->(*) { [ 201, JSON.generate(evil) ] }).budget
    expect(res.body["response"]).to eq("ok]0;pwned[2Jlinha\n\tfim")
    expect(res.body["warnings"]).to eq([ "a[31mb" ])
    expect(res.body.to_s).not_to include("\e")
  end

  describe ".from_env" do
    it "recusa http:// para servidor que não é local (o token iria em texto puro)" do
      expect { described_class.from_env({ "ORBITA_TOKEN" => "t", "ORBITA_URL" => "http://gw.empresa.com" }) }
        .to raise_error(described_class::ConfigError, /https/)
    end

    it "aceita https:// e http:// local" do
      %w[https://gw.empresa.com http://localhost:3100 http://127.0.0.1:3000 http://app.localhost].each do |url|
        expect { described_class.from_env({ "ORBITA_TOKEN" => "t", "ORBITA_URL" => url }) }.not_to raise_error
      end
    end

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
