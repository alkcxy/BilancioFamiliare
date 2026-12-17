class TransfersController < ApplicationController
  before_action :authorize
  before_action :set_transfer, only: %i[show update destroy]

  # GET /transfers.json?page=1&per_page=30
  def index
    @transfers = paginate_list(Transfer.includes(:from_account, :to_account, :user).order(date: :desc, id: :desc))
  end

  # GET /transfers/1.json
  def show; end

  # POST /transfers.json
  def create
    @transfer = Transfer.new(transfer_params)
    @transfer.user = current_user
    if @transfer.save
      render :show, status: :created, location: @transfer
    else
      render json: @transfer.errors, status: :unprocessable_content
    end
  end

  # PATCH/PUT /transfers/1.json
  def update
    if @transfer.update(transfer_params)
      render :show, status: :ok, location: @transfer
    else
      render json: @transfer.errors, status: :unprocessable_content
    end
  end

  # DELETE /transfers/1.json
  def destroy
    @transfer.destroy
    head :no_content
  end

  private

  def set_transfer
    @transfer = Transfer.find(params[:id])
  end

  def transfer_params
    params.require(:transfer).permit(:from_account_id, :to_account_id, :amount, :date, :note, :account_id, :target_balance)
  end
end
