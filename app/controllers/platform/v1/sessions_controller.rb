module Platform
  module V1
    # Login do backoffice: chave do operador + código MFA (SDD §14.6).
    class SessionsController < BaseController
      skip_before_action :authenticate_operator!, only: :create
      rate_limit to: 5, within: 1.minute, only: :create,
                 with: -> { render_error(:too_many_requests, "rate_limited", "Muitas tentativas. Aguarde um minuto.") }

      def create
        operator = authenticate_with_http_token { |key, _| Operator.find_by_api_key(key) }
        if operator.nil?
          return invalid!
        elsif !operator.consume_otp!(params[:otp])
          audit!("platform.session.failed", operator:, target: operator, reason: "otp")
          return invalid!
        end

        session, token = OperatorSession.start!(operator)
        audit!("platform.session.created", operator:, target: operator, session_id: session.id)
        render status: :created, json: { token:, expires_at: session.expires_at.utc.iso8601, operator: operator.as_api_json }
      end

      def show
        render json: { operator: current_operator.as_api_json, expires_at: current_session.expires_at.utc.iso8601 }
      end

      def destroy
        current_session.revoke!
        audit!("platform.session.revoked", target: current_operator, session_id: current_session.id)
        head :no_content
      end

      private

      # Mesma resposta para chave errada e código errado: não revela qual dos dois falhou.
      def invalid! = render_error(:unauthorized, "unauthorized", "Credenciais inválidas.")
    end
  end
end
