require "rails_helper"

RSpec.describe AuditLog do
  let(:team) { create_team(tenant: create_tenant) }
  let(:user) { create_user(team:).first }
  let(:attrs) { { tenant: team.tenant, team:, actor: user, action: "budget.warning" } }

  it "preenche occurred_at automaticamente" do
    expect(AuditLog.create!(attrs).occurred_at).to be_within(5.seconds).of(Time.current)
  end

  it "aceita só as ações previstas no SDD" do
    expect(AuditLog.new(attrs.merge(action: "request.deleted"))).not_to be_valid
  end

  it "é somente leitura depois de gravado" do
    log = AuditLog.create!(attrs)
    expect(log).to be_readonly
    expect { log.update!(model: "x") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    expect { log.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end
end
