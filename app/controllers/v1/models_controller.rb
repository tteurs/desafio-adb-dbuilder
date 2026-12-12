module V1
  # Modelos que o usuário autenticado pode usar agora (SDD §14.5).
  class ModelsController < ApplicationController
    before_action :require_user!
    def index
      render json: { data: ModelAccess.allowed_for(Current.user).map(&:as_api_json) }
    end
  end
end
