class TransfersController < ApplicationController
  include RecurrenceActions

  before_action :authorize
  before_action :set_transfer, only: %i[show update destroy]
  before_action :materialize_due_occurrences, only: %i[index calendar_month calendar_year]

  # GET /transfers.json?page=1&per_page=30&q=...
  def index
    @transfers = Movement.transfers.includes(:from_account, :to_account, :user, :type, :recurrence_rule, :realized_movements).order(date: :desc, id: :desc)
    if params[:q].present?
      key = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q])}%"
      account_ids = Account.where("name like ?", key).select(:id)
      type_ids = Type.where("name like ?", key).select(:id)
      @transfers = @transfers.where("movements.note like :key or movements.from_account_id in (:a) or movements.to_account_id in (:a) or movements.type_id in (:t)",
                                    key: key, a: account_ids, t: type_ids)
    end
    @transfers = paginate_list(@transfers)
  end

  # GET /transfers/1.json
  def show; end

  # POST /transfers.json
  def create
    @transfer = Movement.new(transfer_params)
    @transfer.user ||= current_user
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

  # GET /transfers/calendar/:year/:month.json
  # Realized transfers of the month plus, for future periods, the virtual
  # planned occurrences of recurring transfer masters (flagged planned).
  def calendar_month
    year = params[:year].to_i
    month = params[:month].to_i
    return render json: [] unless (1..12).cover?(month)

    from = Date.new(year, month, 1)
    @transfers = Movement.transfers.by_month(year, month).includes(:from_account, :to_account, :user, :type, :recurrence_rule, :realized_movements).order(:day, :id).to_a
    @transfers = with_planned_transfers(@transfers, from, from.end_of_month, year: year, month: month)
    render :calendar
  end

  # GET /transfers/calendar/year/:year.json
  def calendar_year
    year = params[:year].to_i
    from = Date.new(year, 1, 1)
    @transfers = Movement.transfers.where(year: year).includes(:from_account, :to_account, :user, :type, :recurrence_rule, :realized_movements).order(:date, :id).to_a
    @transfers = with_planned_transfers(@transfers, from, Date.new(year, 12, 31), year: year)
    render :calendar
  end

  # POST /transfers/:id/realize.json?date=2027-03-01
  # Turns a planned occurrence of the master's rule into a real transfer.
  def realize
    with_active_rule_and_date(occurrence_message: "date is not a planned occurrence of this transfer") do |master, rule, date|
      @transfer = Movement.build_occurrence(master, date, amount: rule.effective_amount)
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

  # Planned occurrences of transfer-facade masters (both-sides transfers and
  # one-side adjustments); operation-kind masters never appear here.
  def with_planned_transfers(transfers, from, to, year:, month: nil)
    return transfers unless Movement.future_period?(year, month)

    planned = Movement.planned_occurrences(from_date: from, to_date: to).select { |m| m.transfer? || m.type_id.nil? }
    (transfers + planned).sort_by { |t| [t.date, t.id || 0] }
  end

  # account_id + target_balance drive the adjustment-by-target form: they map
  # onto the virtual attributes that derive amount and sides from the balance.
  # Repeat params pass through the Repeatable accessors like on operations.
  def transfer_params
    prm = params.require(:transfer).permit(:from_account_id, :to_account_id, :amount, :date, :note, :type_id, :user_id, :account_id, :target_balance,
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
