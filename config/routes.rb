Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :platform do
    namespace :v1 do
      resources :sessions, only: :create
      resource :session, only: %i[show destroy]
    end
  end

  namespace :v1 do
    resources :requests, only: %i[create show]
    resource :budget, only: :show
    resources :audit_logs, only: :index
    resources :models, only: :index

    namespace :admin do
      resources :teams, only: %i[index create update]
      resources :users, only: %i[index create update] do
        post :rotate_token, on: :member
      end
      resources :models, only: :index
      resources :model_policies, only: %i[index create destroy]
    end
  end
end
