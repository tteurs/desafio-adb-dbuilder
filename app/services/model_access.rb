# Quais modelos um usuário pode usar agora (SDD §14.3):
# concedidos ao tenant e roteáveis; para cada um vale a política do usuário, senão a da equipe, senão allow.
module ModelAccess
  module_function

  def granted_for(tenant_id)
    LlmModel.routable.joins(:tenant_model_grants).where(tenant_model_grants: { tenant_id: }).cheapest_first.to_a
  end

  def allowed_for(user)
    models = granted_for(user.tenant_id)
    return [] if models.empty?

    policies = ModelPolicy.where(tenant_id: user.tenant_id, llm_model_id: models.map(&:id))
                          .where("user_id = :u OR team_id = :t", u: user.id, t: user.team_id).to_a
    models.select { |m| effect_for(m, user, policies) == "allow" }
  end

  def effect_for(model, user, policies)
    own = policies.find { |p| p.llm_model_id == model.id && p.user_id == user.id }
    team = policies.find { |p| p.llm_model_id == model.id && p.team_id == user.team_id }
    (own || team)&.effect || "allow"
  end
end
