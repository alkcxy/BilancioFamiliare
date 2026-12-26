class ApplicationController < ActionController::Base
  skip_forgery_protection

  private

  def hmac_secret
    @hmac_secret ||= Rails.application.config.bilancio[:token_key_base]
  end

  # Actions reachable with an API token, mapped to the required scope.
  # Anything not listed is forbidden for API tokens; session JWT is unaffected.
  API_TOKEN_ACTION_SCOPES = {
    "Api::V1::OperationsController" => { "create" => "operations:create" },
    "TypesController" => { "index" => "types:read", "create" => "types:create", "update" => "types:update" },
    "AccountsController" => { "index" => "accounts:read", "show" => "accounts:read", "summary" => "accounts:read", "flows" => "accounts:read", "movements" => "accounts:read", "balance" => "accounts:read", "create" => "accounts:create", "update" => "accounts:update" },
    "TransfersController" => { "index" => "transfers:read", "show" => "transfers:read", "create" => "transfers:create", "update" => "transfers:update",
                               "realize" => "transfers:create", "suppress" => "transfers:update", "unsuppress" => "transfers:update",
                               "calendar_month" => "transfers:read", "calendar_year" => "transfers:read" },
    "RecurrencesController" => { "index" => "recurrences:read", "deactivate" => "recurrences:update", "update" => "recurrences:update" },
    "UsersController" => { "index" => "users:read" },
    "OperationsController" => { "index" => "operations:read", "calendar_month" => "operations:read", "calendar_year" => "operations:read",
                                "period_summary" => "operations:read", "forecast" => "operations:read", "chart_data" => "operations:read", "spending_limit_status" => "operations:read", "update" => "operations:update", "realize" => "operations:create", "suppress" => "operations:update", "unsuppress" => "operations:update" }
  }.freeze

  def authorize
    return if User.count.zero?

    token = request.headers["Authorization"].to_s.split(" ").last
    ok = authenticate_with_jwt(token) || authenticate_with_api_token(token)
    return render json: { error: "Not Authorized" }, status: 401 unless ok

    enforce_api_token_scope! if @api_token
  end

  def enforce_api_token_scope!
    scope = API_TOKEN_ACTION_SCOPES.dig(self.class.name, action_name)
    if scope.nil?
      render json: { error: "Not allowed for API tokens" }, status: :forbidden
    else
      require_scope!(scope)
    end
  end

  def current_user
    @current_user_record
  end
  helper_method :current_user

  def authenticate_with_jwt(token)
    payload = JWT.decode token, hmac_secret, true, { exp_leeway: 30, algorithm: "HS512" }
    @current_user_record = User.where(blocked: false).find(payload[0]["user"]["id"])
    true
  rescue JWT::DecodeError, ActiveRecord::RecordNotFound
    false
  end

  def authenticate_with_api_token(token)
    return false if token.blank?

    api_token = ApiToken.authenticate_by_token(token)
    return false unless api_token
    return false if api_token.user.blocked?

    api_token.touch_last_used!
    @api_token = api_token
    @current_user_record = api_token.user
    true
  end

  # Session JWTs have full access; API tokens must carry the scope for the action.
  def require_scope!(scope)
    return true unless @api_token
    return true if @api_token.allows?(scope)

    render json: { error: "Token missing required scope '#{scope}'" }, status: :forbidden
    false
  end

  # Paginates a relation: sets @page/@per_page/@total and returns the limited
  # relation. Default 30 per page, max 100.
  def paginate_list(relation)
    @page = [params[:page].to_i, 1].max
    @per_page = params[:per_page].present? ? [[params[:per_page].to_i, 1].max, 100].min : 30
    @total = relation.count
    relation.limit(@per_page).offset(@per_page * (@page - 1))
  end

  def years
    @years ||= Movement.distinct("year").pluck(:year)
  end
  helper_method :years

  def months
    @months ||= Movement.distinct("month").pluck(:month)
  end
  helper_method :months

  def types
    @types ||= Type.joins(:movements).distinct("id, name").pluck(:id, :name)
  end
  helper_method :types
end
