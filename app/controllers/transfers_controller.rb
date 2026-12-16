class TransfersController < ApplicationController
  before_action :authorize
  before_action :set_transfer, only: [:show, :update, :destroy]

  # GET /transfers.json?page=1&per_page=30
  def index
    @transfers = paginate_list(Transfer.includes(:from_account, :to_account, :user).order(date: :desc, id: :desc))
  end

  # GET /transfers/1.json
  def show
  end

  # POST /transfers.json
  def create
    @transfer = Transfer.new(transfer_params.except(:account_id, :target_balance))
    @transfer.user = current_user
    apply_target_balance(@transfer) if target_balance_mode?
    if @transfer.errors.empty? && @transfer.save
      render :show, status: :created, location: @transfer
    else
      render json: @transfer.errors, status: :unprocessable_content
    end
  end

  # PATCH/PUT /transfers/1.json
  def update
    @transfer.assign_attributes(transfer_params.except(:account_id, :target_balance))
    apply_target_balance(@transfer) if target_balance_mode?
    if @transfer.errors.empty? && @transfer.save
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

    def target_balance_mode?
      params[:transfer]&.key?(:target_balance)
    end

    # Adjustment by desired end balance: derive amount and direction from the
    # difference between target_balance and the account balance on the transfer
    # date (excluding the transfer itself when editing).
    def apply_target_balance(transfer)
      account = Account.find_by(id: params[:transfer][:account_id])
      if account.nil?
        transfer.errors.add(:account_id, "seleziona un conto valido")
        return
      end
      target = begin
        Float(params[:transfer][:target_balance])
      rescue ArgumentError, TypeError
        nil
      end
      if target.nil?
        transfer.errors.add(:target_balance, "deve essere un numero")
        return
      end
      return if transfer.date.nil?

      current = account.balance(transfer.date, except_transfer_id: transfer.persisted? ? transfer.id : nil)
      delta = (target - current).round(2)
      if delta.zero?
        transfer.errors.add(:target_balance, "coincide con il saldo attuale del conto")
        return
      end
      transfer.amount = delta.abs
      if delta.positive?
        transfer.to_account = account
        transfer.from_account = nil
      else
        transfer.from_account = account
        transfer.to_account = nil
      end
    end
end
