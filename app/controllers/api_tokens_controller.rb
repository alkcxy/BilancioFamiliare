class ApiTokensController < ApplicationController
  before_action :authorize
  before_action :set_api_token, only: [:destroy]

  # GET /api_tokens.json
  def index
    render json: current_user.api_tokens.order(created_at: :desc).map { |t|
      { id: t.id, name: t.name, scopes: t.scopes, last_used_at: t.last_used_at, revoked_at: t.revoked_at, created_at: t.created_at }
    }
  end

  # POST /api_tokens.json — the plain token is returned only here, once
  def create
    raw = params[:scopes]
    if raw.present? && !raw.is_a?(Array)
      return render json: { scopes: ["deve essere un array di permessi"] }, status: :unprocessable_content
    end
    if raw.is_a?(Array) && raw.empty?
      return render json: { scopes: ["seleziona almeno un permesso"] }, status: :unprocessable_content
    end
    record, token = ApiToken.create_with_token!(current_user, name: params[:name].presence || "token", scopes: raw)
    render json: { id: record.id, name: record.name, scopes: record.scopes, token: token, created_at: record.created_at }, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render json: e.record.errors, status: :unprocessable_content
  end

  # DELETE /api_tokens/1.json — soft revoke
  def destroy
    @api_token.revoke!
    head :no_content
  end

  private
    def set_api_token
      @api_token = current_user.api_tokens.find(params[:id])
    rescue ActiveRecord::RecordNotFound
      render json: { error: 'Not found' }, status: :not_found
    end
end
