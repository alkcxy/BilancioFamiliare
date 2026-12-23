class TransfersController < ApplicationController
  include RecurrenceActions

  before_action :authorize
  before_action :set_transfer, only: %i[show update destroy]

  # GET /transfers.json?page=1&per_page=30
  def index
    @transfers = paginate_list(Movement.transfers.includes(:from_account, :to_account, :user).order(date: :desc, id: :desc))
  end

  # GET /transfers/1.json
  def show; end

  # POST /transfers.json
  def create
    @transfer = Movement.new(transfer_params)
    @transfer.user = current_user
    if @transfer.save
      render :show, status: :created, location: transfer_url(@transfer.id, format: :json)
    else
      render json: @transfer.errors, status: :unprocessable_content
    end
  end

  # PATCH/PUT /transfers/1.json
  def update
    if @transfer.update(transfer_params)
      render :show, status: :ok, location: transfer_url(@transfer.id, format: :json)
    else
      render json: @transfer.errors, status: :unprocessable_content
    end
  end

  # DELETE /transfers/1.json
  def destroy
    @transfer.destroy
    head :no_content
  end

  # POST /transfers/:id/realize.json?date=2027-03-01
  # Turns a planned occurrence of the master's rule into a real transfer.
  def realize
    with_active_rule_and_date(occurrence_message: "date is not a planned occurrence of this transfer") do |master, _rule, date|
      @transfer = Movement.build_occurrence(master, date)
      if @transfer.save
        render :show, status: :created, location: transfer_url(@transfer.id, format: :json)
      else
        render json: @transfer.errors, status: :unprocessable_content
      end
    end
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ["conto non trovato"] }, status: :unprocessable_content
  end

  private

  # Recurrence member actions look masters up among transfer-kind movements.
  def recurrence_scope
    Movement.transfers
  end

  def set_transfer
    @transfer = Movement.transfers.find(params[:id])
  end

  # account_id + target_balance drive the adjustment-by-target form: they map
  # onto the virtual attributes that derive amount and sides from the balance.
  # Repeat params pass through the Repeatable accessors like on operations.
  def transfer_params
    prm = params.require(:transfer).permit(:from_account_id, :to_account_id, :amount, :date, :note, :type_id, :account_id, :target_balance,
                                           :repeat, :interval_repeat, :type_repeat, :week_repeat, :wday_repeat, :last_date_repeat,
                                           :day_of_month_repeat, suppressed_dates: [])
    attrs = prm.to_h.with_indifferent_access
    if attrs[:target_balance].present?
      attrs[:target_account_id] = attrs.delete(:account_id)
    else
      attrs.delete(:account_id)
      attrs.delete(:target_balance)
    end
    attrs
  end
end
