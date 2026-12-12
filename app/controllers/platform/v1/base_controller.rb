module Platform
  module V1
    # Backoffice da plataforma (SDD §14.6). Autenticação própria: só token de sessão de operador.
    # Não herda do ApplicationController: token de tenant aqui não significa nada.
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      before_action :authenticate_operator!

      rescue_from ActiveRecord::RecordNotFound do
        render_error(:not_found, "not_found", "Recurso não encontrado.")
      end
      rescue_from ActiveRecord::RecordInvalid do |e|
        render_error(:unprocessable_content, "invalid_request", e.record.errors.full_messages.join("; "))
      end

      private

      attr_reader :current_operator, :current_session

      def authenticate_operator!
        @current_session = authenticate_with_http_token { |token, _| OperatorSession.find_live(token) }
        return render_error(:unauthorized, "unauthorized", "Sessão ausente, expirada ou inválida.") unless @current_session
        @current_operator = @current_session.operator
      end

      # support só lê (e abre acesso assistido); ops também altera.
      def require_ops!
        render_error(:forbidden, "forbidden", "Seu perfil (#{current_operator.role}) não altera nada.") unless current_operator.ops?
      end

      def audit!(action, target: nil, operator: current_operator, **metadata)
        PlatformAuditLog.create!(operator:, action:, target_type: target&.class&.name, target_id: target&.id, metadata:)
      end

      def render_error(status, code, message, extra = {})
        render status:, json: { error: { code:, message: }.merge(extra) }
      end
    end
  end
end
