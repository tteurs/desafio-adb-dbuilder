Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :v1 do
    resources :requests, only: %i[create show]
    resource :budget, only: :show
    resources :audit_logs, only: :index
    resources :models, only: :index
  end
end
