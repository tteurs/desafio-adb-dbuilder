require "rails_helper"

RSpec.describe Operator do
  let(:provisioned) { described_class.provision!(name: "Olivia", email: "olivia@orbita.dev", role: "ops") }
  let(:operator) { provisioned[0] }
  let(:secret) { provisioned[2] }

  it "guarda só o hash da chave e o segredo MFA criptografado" do
    _, key, = provisioned
    row = described_class.connection.select_one("SELECT api_key_digest, otp_secret FROM operators WHERE id = #{operator.id}")
    expect(row["api_key_digest"]).not_to include(key)
    expect(row["otp_secret"]).not_to include(secret)
    expect(operator.reload.otp_secret).to eq(secret)
  end

  it "o mesmo código MFA não entra duas vezes" do
    code = Totp.code(secret)
    expect(operator.consume_otp!(code)).to be true
    expect(operator.consume_otp!(code)).to be false
  end

  it "operador desativado não é encontrado pela chave" do
    _, key, = provisioned
    operator.update!(disabled_at: Time.current)
    expect(described_class.find_by_api_key(key)).to be_nil
  end

  it "perfil só support ou ops" do
    expect(described_class.new(role: "root")).not_to be_valid
  end
end
