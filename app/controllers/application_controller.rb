class ApplicationController < ActionController::Base
  skip_forgery_protection

  private
  def hmac_secret
    @hmac_secret ||= Rails.application.config.bilancio[:token_key_base]
  end

  def authorize
    return if User.count == 0
    token = request.headers["Authorization"].to_s.split(' ').last
    return if authenticate_with_jwt(token) || authenticate_with_api_token(token)
    render json: { error: 'Not Authorized' }, status: 401
  end

  def current_user
    @current_user_record
  end
  helper_method :current_user

  def authenticate_with_jwt(token)
    payload = JWT.decode token, hmac_secret, true, { exp_leeway: 30, algorithm: 'HS512' }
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
    @current_user_record = api_token.user
    true
  end

  def years
    @years ||= Operation.distinct('year').pluck(:year)
  end
  helper_method :years

  def months
    @months ||= Operation.distinct('month').pluck(:month)
  end
  helper_method :months

  def types
    @Type ||= Type.joins(:operations).distinct('id, name').pluck(:id, :name)
  end
  helper_method :types
end
