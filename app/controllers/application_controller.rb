class ApplicationController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :authenticate!

  rescue_from ActiveRecord::RecordNotFound do
    render_error(:not_found, "not_found", "Recurso não encontrado.")
  end

  private

  # O tenant vem SEMPRE do token, nunca do corpo ou de um header livre (SDD §5).
  # Token de acesso assistido (SDD §14.7) dá visão de admin do tenant, só para leitura.
  def authenticate!
    authenticate_with_http_token do |token, _|
      if (user = User.find_by_token(token))
        Current.user = user
        Current.tenant = user.tenant
      elsif (imp = Impersonation.find_live(token))
        Current.impersonation = imp
        Current.tenant = imp.tenant
      end
    end
    return render_error(:unauthorized, "unauthorized", "Token ausente ou inválido.") unless Current.tenant

    if Current.impersonation && !(request.get? || request.head?)
      render_error(:forbidden, "read_only", "Acesso assistido é somente leitura.")
    end
  end

  # Admin do tenant, ou operador em acesso assistido (que vê como admin, sem alterar nada).
  def admin_view? = Current.user&.admin? || Current.impersonation.present?

  # Rotas que dependem de um usuário de verdade (equipe, pedidos próprios).
  def require_user!
    render_error(:forbidden, "forbidden", "Rota de usuário; no acesso assistido use /v1/admin.") unless Current.user
  end

  def render_error(status, code, message, extra = {})
    render status:, json: { error: { code:, message: }.merge(extra) }
  end
end
