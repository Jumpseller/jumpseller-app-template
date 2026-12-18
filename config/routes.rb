Rails.application.routes.draw do
  root "home#index"

  resources :products, only: %i[index update], constraints: { id: /\d+/ } do
    resources :variants, only: :update, controller: "product_variants", constraints: { product_id: /\d+/, id: /\d+/ }
  end
  get "product_panel", to: "product_panels#show", as: :product_panel
  resources :orders, only: :index
  resources :customers, only: :index
  resource :storefront_script, only: %i[show create destroy]
  resources :webhook_deliveries, only: :show, constraints: { id: /\d+/ }

  get "auth/jumpseller", to: "oauth#start", as: :jumpseller_oauth_start
  get "auth/jumpseller/callback", to: "oauth#callback", as: :jumpseller_oauth_callback

  get "webhooks/jumpseller", to: "webhooks#probe"
  post "webhooks/jumpseller", to: "webhooks#create", as: :jumpseller_webhooks
  post "webhooks/app_uninstalled/:store_id", to: "uninstalls#create", as: :app_uninstalled

  get "up" => "rails/health#show", as: :rails_health_check
end
