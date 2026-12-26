Rails.application.routes.draw do
  # MCP endpoint (Streamable HTTP): Rack app with its own ApiToken auth, mounted
  # before the SPA catch-all so GET/POST/DELETE on /mcp never reach vue#index.
  mount ->(env) { Rails.application.config.x.mcp_endpoint.call(env) } => "/mcp"

  post "/login" => "sessions#create"
  get "/auth/sso" => "sso#show"

  namespace :api do
    namespace :v1 do
      post "/operations" => "operations#create"
    end
  end
  resources :api_tokens, only: %i[index create destroy]

  root to: "vue#index"

  # SPA catch-all: browser navigations (Accept: text/html) to non-API paths get the
  # Vue app and are routed client-side; API calls fall through to the routes below.
  # /cable (ActionCable, mounted after these routes) must stay reachable.
  get "*path", to: "vue#index", format: false,
               constraints: ->(req) { !req.path.start_with?("/cable") && !req.path.downcase.end_with?(".json") && req.format.html? }

  resources :types
  resources :accounts, only: %i[index show create update destroy] do
    collection do
      get "summary"
      get "flows"
    end
    member do
      get "movements"
      get "balance"
    end
  end
  resources :transfers, only: %i[index show create update destroy] do
    member do
      post "realize"
      post "suppress"
      post "unsuppress"
    end
    collection do
      get "/calendar/:year/:month" => "transfers#calendar_month", :as => :calendar_month, :constraints => { year: /\d{4}/, month: /\d{1,2}/ }
      get "/calendar/year/:year" => "transfers#calendar_year", :as => :calendar_year, :constraints => { year: /\d{4}/ }
    end
  end
  resources :operations do
    member do
      post "realize"
      post "suppress"
      post "unsuppress"
    end
    collection do
      get "/:year/:month" => "operations#calendar_month", :as => :calendar_month, :constraints => { year: /\d{4}/, month: /\d{1,2}/ }
      get "/year/:year" => "operations#calendar_year", :as => :calendar_year, :constraints => { year: /\d{4}/ }
      get "max"
      get "spending_vs_income"
      get "forecast"
      get "period_summary/:year" => "operations#period_summary", :as => :period_summary_year, :constraints => { year: /\d{4}/ }
      get "period_summary/:year/:month" => "operations#period_summary", :as => :period_summary_month, :constraints => { year: /\d{4}/, month: /\d{1,2}/ }
      get "chart_data"
      get "spending_limit_status"
      post "bulk"
      post "extract"
      post "check_duplicates"
      post "check_contextual"
    end
  end
  resources :recurrences, only: %i[index update] do
    member do
      post "deactivate"
    end
  end
  resources :users, except: :destroy
end
