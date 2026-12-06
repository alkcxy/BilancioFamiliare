class SsoController < ApplicationController
  def show
    unless Rails.application.config.bilancio[:authelia_enabled]
      render json: { error: 'SSO not enabled' }, status: :not_found and return
    end

    # The Remote-* headers are only trustworthy when the request comes from the
    # reverse proxy after an Authelia auth_request. If a shared secret is
    # configured, require it: a direct hit on the Rails port must not mint JWTs.
    secret = Rails.application.config.bilancio[:sso_internal_secret]
    if secret.present? &&
       !ActiveSupport::SecurityUtils.secure_compare(request.headers['X-Sso-Internal'].to_s, secret)
      render json: { error: 'Forbidden' }, status: :forbidden and return
    end

    email = request.headers['Remote-Email']
    unless email.present?
      render json: { error: 'Missing Authelia headers' }, status: :bad_request and return
    end

    user = User.where(blocked: false).find_by(email: email)
    unless user
      render json: { error: 'Forbidden' }, status: :forbidden and return
    end

    token = JWT.encode(
      { user: { id: user.id, name: user.name, email: user.email }, exp: 24.hours.from_now.to_i },
      hmac_secret,
      'HS512'
    )
    render json: { status: true, token: token }
  end
end
