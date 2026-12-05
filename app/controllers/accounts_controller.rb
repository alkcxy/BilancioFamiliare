class AccountsController < ApplicationController
  before_action :authorize
  before_action :set_account, only: [:show, :update, :destroy]

  # GET /accounts.json
  def index
    @accounts = Account.order("name ASC")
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
    @account.destroy
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private
    def set_account
      @account = Account.find(params[:id])
    end

    def account_params
      params.require(:account).permit(:name, :iban)
    end
end
