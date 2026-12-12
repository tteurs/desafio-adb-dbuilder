require "rails_helper"

# Sem transação de teste: cada thread precisa ver o que a outra gravou de verdade.
RSpec.describe "Concorrência no orçamento", type: :request do
  self.use_transactional_tests = false

  after { [ AuditLog, AiRequest, ModelPolicy, User, Team, TenantModelGrant, Tenant ].each(&:delete_all) }

  it "dois pedidos simultâneos com saldo para um só: só um passa" do
    tenant = create_tenant
    lite = LlmAdapters.fetch("orbita-lite")
    prompt = "Qual o prazo?"
    estimated = lite.estimated_cost_usd(prompt)
    c = lite.complete(prompt:, task_type: "qa")
    actual = lite.cost_usd(c.input_tokens, c.output_tokens)
    # Cabe 1 pedido (0 + estimado <= limite), mas não 2 (real + estimado > limite).
    team = create_team(tenant:, budget: (estimated + actual / 2).round(6).to_s)
    user, = create_user(team:)

    # Modelo "lento" para garantir que as duas threads estejam em voo ao mesmo tempo.
    allow_any_instance_of(LlmAdapters::OrbitaLite).to receive(:complete).and_wrap_original do |m, **kw|
      sleep 0.3
      m.call(**kw)
    end

    results = Array.new(2) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          ProcessAiRequest.call(user: User.find(user.id), prompt:, task_type: "qa")
        end
      end
    end.map(&:value)

    expect(results.map { _1.ai_request.status }.sort).to eq(%w[blocked completed])
  end
end
