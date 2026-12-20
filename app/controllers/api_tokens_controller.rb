class ApiTokensController < ApplicationController
  before_action :authorize
  before_action :set_api_token, only: [:destroy]

  # GET /api_tokens.json
  def index
    render json: current_user.api_tokens.order(created_at: :desc).map { |t|
      { id: t.id, name: t.name, scopes: t.scopes, last_used_at: t.last_used_at, revoked_at: t.revoked_at, expires_at: t.expires_at, created_at: t.created_at }
    }
  end

  # POST /api_tokens.json — the plain token is returned only here, once
  def create
    return render json: { name: ["inserisci un nome per il token"] }, status: :unprocessable_content if params[:name].blank?

    raw = params[:scopes]
    return render json: { scopes: ["deve essere un array di permessi"] }, status: :unprocessable_content if raw.present? && !raw.is_a?(Array)
    return render json: { scopes: ["seleziona almeno un permesso"] }, status: :unprocessable_content if raw.is_a?(Array) && raw.empty?

    expires_at = parse_expires_at(params[:expires_at])
    return if expires_at == :invalid

    record, token = ApiToken.create_with_token!(current_user, name: params[:name].to_s.strip, scopes: raw, expires_at: expires_at)
    render json: { id: record.id, name: record.name, scopes: record.scopes, token: token, expires_at: record.expires_at, created_at: record.created_at }, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: e.record.errors, status: :unprocessable_content
  end

  # DELETE /api_tokens/1.json — soft revoke
  def destroy
    @api_token.revoke!
    head :no_content
  end

  private

  # nil = never expires; :invalid = unparsable date (422 already rendered)
  def parse_expires_at(raw)
    return nil if raw.blank?

    date = begin
      Date.parse(raw.to_s)
    rescue StandardError
      nil
    end
    unless date
      render json: { expires_at: ["data non valida (usa YYYY-MM-DD)"] }, status: :unprocessable_content
      return :invalid
    end
    date.end_of_day.in_time_zone
  end

  def set_api_token
    @api_token = current_user.api_tokens.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Not found" }, status: :not_found
  end
end
