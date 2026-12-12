# Quais modelos um usuário pode usar agora (SDD §14.3): concedidos ao tenant e roteáveis.
module ModelAccess
  module_function

  def allowed_for(user)
    LlmModel.routable.joins(:tenant_model_grants).where(tenant_model_grants: { tenant_id: user.tenant_id }).cheapest_first.to_a
  end
end
