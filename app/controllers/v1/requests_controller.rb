module V1
  class RequestsController < ApplicationController
    before_action :require_user!, only: :create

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
  end
end
