require "rails_helper"

RSpec.describe Totp do
  # Vetores do apêndice B da RFC 6238 (SHA1, segredo ASCII "12345678901234567890"), com 8 dígitos.
  let(:secret) { Base32.encode("12345678901234567890") }

  it "bate com os vetores oficiais da RFC 6238" do
    { 59 => "94287082", 1_111_111_109 => "07081804", 1_111_111_111 => "14050471",
      1_234_567_890 => "89005924", 2_000_000_000 => "69279037" }.each do |t, expected|
      expect(described_class.code(secret, at: Time.at(t), digits: 8)).to eq(expected)
    end
  end

  it "aceita o código atual e o de um passo atrás (relógio atrasado), não o de dois passos" do
    now = Time.at(1_700_000_000)
    expect(described_class.verify(secret, described_class.code(secret, at: now), at: now)).to be_a(Integer)
    expect(described_class.verify(secret, described_class.code(secret, at: now - 30), at: now)).to be_a(Integer)
    expect(described_class.verify(secret, described_class.code(secret, at: now - 60), at: now)).to be_nil
  end

  it "recusa passo já usado (impede reuso do mesmo código)" do
    now = Time.at(1_700_000_000)
    code = described_class.code(secret, at: now)
    step = described_class.verify(secret, code, at: now)
    expect(described_class.verify(secret, code, at: now, after_step: step)).to be_nil
  end

  it "recusa formato inválido" do
    expect(described_class.verify(secret, "12a456")).to be_nil
    expect(described_class.verify(secret, nil)).to be_nil
  end

  it "segredo novo tem 160 bits em base32 e URI de provisionamento" do
    s = described_class.generate_secret
    expect(Base32.decode(s).bytesize).to eq(20)
    expect(described_class.provisioning_uri(s, "op@x.dev")).to start_with("otpauth://totp/Orbita:op%40x.dev?secret=#{s}")
  end
end

RSpec.describe Base32 do
  it "codifica e decodifica (RFC 4648)" do
    expect(described_class.encode("foobar")).to eq("MZXW6YTBOI")
    expect(described_class.decode("MZXW6YTBOI")).to eq("foobar")
    expect { described_class.decode("1!") }.to raise_error(ArgumentError)
  end
end
