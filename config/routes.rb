Rails.application.routes.draw do
  devise_for :users, controllers: {
    sessions: "users/sessions", passwords: "users/passwords",
    confirmations: "users/confirmations", unlocks: "users/unlocks"
  }
  get "test-print", to: "test_prints#show", as: :test_print
  get "test-print/:event_id/:kind/label", to: "test_prints#label", as: :test_label, constraints: { kind: /checklist|luggage/ }
  get "admin/capwatch", to: "directory_refreshes#show", as: :admin_capwatch
  post "admin/capwatch", to: "directory_refreshes#create"
  get "admin/performance", to: "performance#show", as: :admin_performance
  mount MissionControl::Jobs::Engine, at: "/admin/jobs", as: :mission_control_jobs

  resources :accounts, only: %i[index create] do
    post :invite, on: :collection
  end
  resources :account_provisions, only: %i[new create] do
    post :review, on: :collection
  end
  resource :activation, only: %i[show create]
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
    root "users/sessions#new"
    get "users/initial_password", to: "users/sessions#initial_password", as: :initial_password
    patch "users/initial_password", to: "users/sessions#set_initial_password"
    get "users/verification", to: "users/sessions#verification", as: :user_verification
    post "users/verification", to: "users/sessions#verify"
    delete "users/verification", to: "users/sessions#cancel_verification"
  end
  resource :profile, only: %i[show update]
  resource :user_security, controller: "user_security", only: %i[show edit update]
  resource :two_factor, only: %i[show new create destroy]
  resource :two_factor_rules, only: %i[show update]
  resources :training_editions, only: %i[new create]
  resource :audit_log, only: :show
  resources :events, only: %i[index show new create edit update] do
    resource :audit_log, only: :show
    resources :permissions, controller: "event_permissions", only: %i[index create update] do
      collection do
        patch :save_person
        post :save_group
        patch :change_members
        delete :remove_group
        post :save_set
        post :copy_set
        delete :remove_set
        delete :revoke
        patch :approve
      end
    end
    resource :meal_settings, only: %i[edit update]
    resources :scheduled_meals, except: %i[index show] do
      post :open, on: :member
    end
    resources :meals, only: %i[index show create] do
      member do
        post :record
        patch :undo
        patch :close
        patch :reopen
        get :live
      end
    end
    resources :arrival_windows, only: %i[index create] do
      post :open, on: :member
      patch :assign, on: :collection
    end
    resource :training_schedule, only: :show, path: "training" do
      post :configure
      patch :mode
      post :copy
      post :revert
      post :publish
    end
    resources :training_sessions, except: %i[index show], path: "training/sessions"
    resource :safety_dashboard, path: "safety", only: %i[show edit update] do
      get :forecast
      post :retry_source
      get :conditions
      post :refresh
    end
    resource :command_dashboard, path: "command", only: :show do
      get :live
      get :display
    end
    resource :my_unit, path: "my-unit", only: %i[show create]
    resource :location_scan, path: "accountability/locations", only: %i[show create]
    resource :accountability, only: :show do
      get :live
      get :report
      get :additions
      post :snapshot
      post :add
      post :start
      get :review
      post :finish
      post :transition
      post :scan
      get :checks
      delete :delete_check
      post :check
      post :confirm
      post :close
    end
    resource :logistics, controller: "logistics", only: :show do
      post :issue
      post :receive
    end
    resources :members, only: [] do
      resources :notes, controller: "member_notes", only: %i[index create update] do
        patch :revise, on: :member
        patch :redaction, on: :collection
      end
    end
    resources :attendees, only: :show do
      member do
        patch :sign_in_approval
        patch :late
        post :move
        get :label
      end
    end
    resources :event_organizations, path: "organizations", as: :organizations, except: %i[index show]
    resource :room_keys, path: "housing/keys", only: :show, controller: "room_keys" do
      get :holder
      post :report_loss
      patch :recover
      patch :inventory
      post :issue
      patch :check_in
    end
    resource :housing, only: :show, controller: "housing" do
      post :building
      patch :rename
      delete :remove_building
      post :room
      patch :edit_room
      delete :remove_room
      patch :assign
      patch :release
      post :exempt
      delete :restore
    end
    resources :staff_shirt_sizes, only: %i[index update], param: :person_id
    resource :shirt_sizes, only: %i[show update] do
      patch :lock
    end
    resources :apparel_exclusions, only: %i[edit update], param: :person_id
    resource :apparel_plan, only: %i[edit update]
    get "reports", to: "reports/catalog#show", as: :reports
    namespace :reports do
      get "notes", to: "notes#show", as: :notes
      post "notes", to: "notes#search"
      resource :staff_directory, only: :show, path: "staff-directory" do
        resources :contacts, only: %i[edit update], controller: "staff_contacts", param: :person_id
      end
      get "meal-headcounts", to: "meals#show", as: :meal_headcounts
      get "shirt-order", to: "shirts#order", as: :shirt_order
      get "shirt-distribution", to: "shirts#distribution", as: :shirt_distribution
      get "dormitory-rosters", to: "housing#rosters", as: :dormitory_rosters
      get "lost-keys", to: "lost_keys#show", as: :lost_keys
      get "door-cards", to: "housing#cards", as: :door_cards
      resource :flight_rosters, path: "flight-rosters", only: :show
    end
    resource :roster, only: :show do
      post :preview
      post :import
      patch :assign
    end
    resources :students, only: %i[edit update]
    resources :staff_assignments, path: "staff", only: %i[new create edit update destroy]
  end
  resources :people, only: %i[index new create edit update]
  resources :role_assignments, only: %i[index create destroy]
end
