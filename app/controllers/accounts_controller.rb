class AccountsController < ApplicationController
  before_action :authorize
  before_action :set_account, only: %i[show update destroy balance]
  # operations/transfers change balances without touching the account row:
  # their max updated_at is part of the cache key so cached pages never go stale
  before_action :set_balance_stamp, only: %i[index show movements]

  # GET /accounts.json
  def index
    @accounts = paginate_list(Account.order("name ASC"))
    @balances = Account.all.to_h { |a| [a.id, a.balance] }
  end

  # GET /accounts/1.json
  def show; end

  # GET /accounts/summary.json — per-account balances, total, cash balance and totals by kind.
  # cash_balance is the first cash account's balance; totals_by_kind.cash sums all cash accounts.
  # Optional account_ids (comma-separated) restricts rows and totals to those accounts.
  def summary
    accounts = Account.order(:name)
    if params[:account_ids].present?
      ids = params[:account_ids].to_s.split(",").filter_map { |s| Integer(s.strip, exception: false) }
      if ids.empty?
        render json: { error: "account_ids must contain at least one valid id" }, status: :unprocessable_content
        return
      end
      accounts = accounts.where(id: ids)
    end
    accounts = accounts.to_a
    @last_activity = Account.last_activity_map
    @rows = accounts.map { |a| { account: a, balance: a.balance, last_activity: @last_activity[a.id] } }
    @total_balance = @rows.sum { |r| r[:balance] }
    cash = accounts.find(&:cash?)
    @cash_balance = cash ? cash.balance : 0
    by_kind = @rows.group_by { |r| r[:account].kind }.transform_values { |rs| rs.sum { |r| r[:balance] } }
    @totals_by_kind = Account::KINDS.index_with { |kind| by_kind.fetch(kind, 0) }
  end

  # GET /accounts/flows.json?year=2026&month=12 — cash flows for a period:
  # transfers between accounts aggregated by ordered pair, and in/out totals
  # per account (operations plus transfers, adjustments included), plus the
  # current balance of each account.
  def flows
    period = flows_period
    return if period.nil?

    year, month = period
    # Query the normalized year/month columns: they are indexed, date is not on operations.
    scope = month ? { year: year, month: month } : { year: year }
    transfers = Transfer.where(scope).includes(:from_account, :to_account).to_a
    render json: {
      year: year, month: month, years: flows_years,
      between_accounts: flows_between(transfers),
      per_account: flows_per_account(scope, transfers)
    }
  end

  # GET /accounts/1/movements.json — operations and transfers on the account since opening_date
  def movements
    @account = Account.find(params[:id])
    from = @account.opening_date
    ops = Operation.where(account_id: @account.id).where("date >= ?", from).includes(:type, :user).order(date: :desc, id: :desc).limit(50).map do |o|
      { kind: "operation", id: o.id, date: o.date, amount: (o.sign == "+" ? o.amount : -o.amount), note: o.note, type_name: o.type&.name, sign: o.sign }
    end
    trs = Transfer.where("(from_account_id = ? OR to_account_id = ?) AND date >= ?", @account.id, @account.id, from).includes(:from_account, :to_account, :user).order(
      date: :desc, id: :desc
    ).limit(50).map do |t|
      amount = t.to_account_id == @account.id ? t.amount : -t.amount
      { kind: t.adjustment? ? "adjustment" : "transfer", id: t.id, date: t.date, amount: amount, note: t.note, sign: amount >= 0 ? "+" : "-" }
    end
    @movements = (ops + trs).sort_by { |m| [m[:date], m[:id]] }.reverse.first(100)
  end

  # GET /accounts/1/balance.json?as_of=2027-01-31&except_transfer_id=5
  def balance
    raw = params[:as_of]
    if raw.present? && !raw.is_a?(String)
      render json: { error: "as_of must be a valid date" }, status: :unprocessable_content
      return
    end
    as_of = raw.present? ? Date.parse(raw) : Date.current
    except = params[:except_transfer_id].presence
    render json: { account_id: @account.id, as_of: as_of, balance: @account.balance(as_of, except_transfer_id: except) }
  rescue Date::Error, TypeError
    render json: { error: "as_of must be a valid date" }, status: :unprocessable_content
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
        o.as_json(include: { type: { only: %i[id name spending_roof spending_limit] }, user: { only: %i[id name] },
                             account: { only: %i[id name iban kind user_id description] } })
      end
      ActionCable.server.broadcast "operations", { method: "update", message: payload, max: updated_at.to_i, year: year }
    end
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private

  def flows_period
    raw_year = params[:year].presence
    year = raw_year ? Integer(raw_year.to_s, exception: false) : Date.current.year
    raw_month = params[:month].presence
    month = raw_month ? Integer(raw_month.to_s, exception: false) : nil
    # Same format and range rules as OperationsController#period_summary.
    year_ok = year.present? && (raw_year.blank? || (raw_year.to_s.match?(/\A\d{4}\z/) && year.between?(2000, 2100)))
    month_ok = raw_month.blank? || (raw_month.to_s.match?(/\A\d{1,2}\z/) && month.present? && (1..12).cover?(month))
    return [year, month] if year_ok && month_ok

    render json: { error: "invalid year or month" }, status: :unprocessable_content
    nil
  end

  def flows_years
    (Operation.distinct.pluck(:year) + Transfer.distinct.pluck(:year)).uniq.sort.reverse
  end

  def flows_between(transfers)
    transfers.reject(&:adjustment?).group_by { |t| [t.from_account_id, t.to_account_id] }.map do |(from_id, to_id), rows|
      {
        from_id: from_id, from_name: rows.first.from_account.name,
        to_id: to_id, to_name: rows.first.to_account.name,
        amount: rows.sum(&:amount).to_f
      }
    end
  end

  def flows_per_account(scope, transfers)
    ops = Operation.where(scope).where.not(account_id: nil).group(:account_id, :sign).sum(:amount)
    incoming = transfers.select(&:to_account_id).group_by(&:to_account_id).transform_values { |rows| rows.sum(&:amount) }
    outgoing = transfers.select(&:from_account_id).group_by(&:from_account_id).transform_values { |rows| rows.sum(&:amount) }
    Account.order(:name).map do |account|
      {
        account_id: account.id, name: account.name, kind: account.kind,
        balance: account.balance,
        in: ops.fetch([account.id, "+"], 0).to_f + incoming.fetch(account.id, 0).to_f,
        out: ops.fetch([account.id, "-"], 0).to_f + outgoing.fetch(account.id, 0).to_f
      }
    end
  end

  def set_balance_stamp
    @balance_stamp = [Operation.cache_stamp, Transfer.cache_stamp]
    @last_activity = Account.last_activity_map
  end

  def set_account
    @account = Account.find(params[:id])
  end

  def account_params
    params.require(:account).permit(:name, :iban, :kind, :allow_negative, :opening_balance, :opening_date, :user_id, :description)
  end
end
