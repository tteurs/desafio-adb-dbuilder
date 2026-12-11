class ApplicationController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :authenticate!

  rescue_from ActiveRecord::RecordNotFound do
    render_error(:not_found, "not_found", "Recurso não encontrado.")
  end

  private

  # O tenant vem SEMPRE do token, nunca do corpo ou de um header livre (SDD §5).
  def authenticate!
    user = authenticate_with_http_token { |token, _| User.find_by_token(token) }
    return render_error(:unauthorized, "unauthorized", "Token ausente ou inválido.") unless user

    Current.user = user
    Current.tenant = user.tenant
  end

  def render_error(status, code, message, extra = {})
    render status:, json: { error: { code:, message: }.merge(extra) }
  end
end
