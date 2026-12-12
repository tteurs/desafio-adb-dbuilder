# Contexto da requisição HTTP atual. Definido só pelo controller base, a partir do token.
class Current < ActiveSupport::CurrentAttributes
  attribute :user, :tenant, :impersonation
end
