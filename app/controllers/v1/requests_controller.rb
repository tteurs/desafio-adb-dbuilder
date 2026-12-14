module V1
  class RequestsController < ApplicationController
    before_action :require_user!, only: :create
    before_action :deny_content_to_impersonation, only: :show

    def create
      result = ProcessAiRequest.call(user: Current.user, prompt: params[:prompt],
                                     client: params[:client], task_type: params[:task_type])
      if result.blocked?
        render_error(:payment_required, "budget_exceeded", result.warnings.first, budget: result.budget.as_json)
      else
        render status: :created, json: AiRequestPresenter.call(result.ai_request, budget: result.budget, warnings: result.warnings)
      end
    rescue ProcessAiRequest::NoModelAllowed => e
      render_error(:forbidden, "no_model_allowed", e.message)
    rescue ProcessAiRequest::Invalid => e
      render_error(:unprocessable_content, "invalid_request", e.message)
    end

    def show
      scope = Current.tenant.ai_requests
      scope = scope.where(user: Current.user) unless admin_view?
      render json: AiRequestPresenter.call(scope.find(params[:id]))
    end

    private

    # Acesso assistido vê metadados (auditoria, custo, modelo), nunca o conteúdo da conversa,
    # mesmo mascarado: suporte não precisa ler o que o cliente escreveu (SDD §14.7).
    def deny_content_to_impersonation
      return unless Current.impersonation

      render_error(:forbidden, "content_restricted", "Acesso assistido não lê o conteúdo dos pedidos; use a auditoria.")
    end
  end
end
