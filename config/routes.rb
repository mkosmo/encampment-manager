Rails.application.routes.draw do
  devise_for :users
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  # get "offline" => "rails/pwa#offline", as: :pwa_offline

  get "privacy", to: "pages#privacy"
  get "terms", to: "pages#terms"

  authenticated :user do
    root "events#index", as: :dashboard
  end
  devise_scope :user do
    root "devise/sessions#new"
  end
  resource :two_factor, only: %i[show new create destroy]
  resource :two_factor_rules, only: %i[show update]
  resources :events, only: %i[index show create edit update] do
    resources :event_organizations, path: "organizations", as: :organizations, except: %i[index show]
    resource :roster, only: :show do
      post :preview
      post :import
      patch :assign
    end
    resources :students, only: %i[edit update]
    resources :staff_assignments, path: "staff", only: %i[new create edit update destroy]
  end
  resources :role_assignments, only: %i[index create destroy]
end
