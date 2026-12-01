Rails.application.routes.draw do

  # API endpoints require an explicit .json extension, so clean SPA paths
  # (e.g. GET /operations/123 as HTML) fall through to the catch-all below
  scope format: true, constraints: { format: /json/ } do
    resources :withdrawals do
      collection do
        get '/all' => 'withdrawals#all', :as => :all
        get '/archive' => 'withdrawals#archive', :as => :archive
        post 'check_duplicates'
        post 'check_contextual'
      end
    end
    resources :types
    resources :operations do
      collection do
        get '/:year/:month' => 'operations#calendar_month', :as => :calendar_month, :constraints => { :year => /\d{4}/, :month => /\d{1,2}/ }
        get '/year/:year' => 'operations#calendar_year', :as => :calendar_year, :constraints => { :year => /\d{4}/ }
        get 'max'
        get 'spending_vs_income'
        post 'bulk'
        post 'extract'
        post 'check_duplicates'
        post 'check_contextual'
      end
    end
    resources :users , except: :destroy
  end

  post '/login' => 'sessions#create'
  get '/auth/sso' => 'sso#show'

  root :to => 'vue#index'

  # SPA catch-all: every other HTML GET gets the Vue app and is routed client-side.
  # /cable (ActionCable, mounted after these routes) must stay reachable.
  get '*path', to: 'vue#index', format: false,
    constraints: ->(req) { !req.path.start_with?('/cable') && req.headers['Accept'].to_s.include?('text/html') }

end
