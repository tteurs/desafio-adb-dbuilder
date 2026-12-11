require "rails_helper"

RSpec.describe PiiMasker do
  it "mascara e-mail e CPF formatado" do
    r = described_class.call("Fale com ana@x.com, CPF 529.982.247-25.")
    expect(r.text).to eq("Fale com [EMAIL_1], CPF [CPF_1].")
    expect(r.count).to eq(2)
  end

  it "mascara CPF só com dígitos quando o verificador é válido" do
    expect(described_class.call("cpf 52998224725").text).to eq("cpf [CPF_1]")
  end

  it "não mascara 11 dígitos que não são CPF (pedido, telefone)" do
    expect(described_class.call("pedido 12345678901").text).to eq("pedido 12345678901")
    expect(described_class.call("cpf 111.111.111-11").text).to include("111.111.111-11")
  end

  it "reaproveita o marcador para o mesmo valor e numera valores diferentes" do
    r = described_class.call("a@x.com, A@X.com e b@y.com")
    expect(r.text).to eq("[EMAIL_1], [EMAIL_1] e [EMAIL_2]")
    expect(r.count).to eq(3)
  end

  it "não altera texto sem PII" do
    expect(described_class.call("bom dia").count).to eq(0)
  end
end
