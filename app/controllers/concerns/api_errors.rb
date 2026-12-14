# Formato único de erro da API ({"error": {"code", "message"}}) e o 404 padrão, para o Gateway e o backoffice.
module ApiErrors
  extend ActiveSupport::Concern

  included do
    rescue_from ActiveRecord::RecordNotFound do
      render_error(:not_found, "not_found", "Recurso não encontrado.")
    end
  end

  private

  def render_error(status, code, message, extra = {})
    render status:, json: { error: { code:, message: }.merge(extra) }
  end
end
