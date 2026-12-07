class AccountsController < ApplicationController
  before_action :authorize
  before_action :set_account, only: [:show, :update, :destroy]

  # GET /accounts.json
  def index
    @accounts = paginate_list(Account.order("name ASC"))
  end

  # GET /accounts/1.json
  def show
  end

  # POST /accounts.json
  def create
    @account = Account.new(account_params)
    respond_to do |format|
      if @account.save
        format.json { render :show, status: :created, location: @account }
      else
        format.json { render json: @account.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /accounts/1.json
  def update
    respond_to do |format|
      if @account.update(account_params)
        format.json { render :show, status: :ok, location: @account }
      else
        format.json { render json: @account.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /accounts/1.json
  def destroy
    updated_at = Time.current
    ops = @account.operations.includes(:type, :user).to_a
    @account.destroy # dependent: :nullify clears account_id
    ops.each { |o| o.update_column(:updated_at, updated_at) }
    ops.group_by(&:year).each do |year, year_ops|
      payload = year_ops.map do |o|
        o.as_json(include: { type: { only: [:id, :name, :spending_roof, :spending_limit] }, user: { only: [:id, :name] }, account: { only: [:id, :name, :iban, :cash, :description] } })
      end
      ActionCable.server.broadcast 'operations', { method: 'update', message: payload, max: updated_at.to_i, year: year }
    end
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private
    def set_account
      @account = Account.find(params[:id])
    end

    def account_params
      params.require(:account).permit(:name, :iban, :cash, :description)
    end
end
