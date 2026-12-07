class WithdrawalsController < ApplicationController
  before_action :authorize
  before_action :set_withdrawal, only: [:show, :edit, :update, :destroy]

  # GET /withdrawals.json?page=1&per_page=30 — open withdrawals, optionally filtered by user_id
  def index
    base = Withdrawal.where(complete: false).includes(:operations, :user, :account).order(date: :desc, id: :desc)
    base = base.where(user_id: params[:user_id]) if params[:user_id].present?
    @withdrawals = paginate_list(base)
  end

  # GET /withdrawals/all.json?page=1&per_page=30
  def all
    @withdrawals = paginate_list(Withdrawal.where(archive: false).includes(:operations, :user, :account).order(date: :desc, id: :desc))
  end

  # GET /withdrawals/archive.json?page=1&per_page=30
  def archive
    @withdrawals = paginate_list(Withdrawal.where(archive: true, complete: true).includes(:operations, :user, :account).order(date: :desc, id: :desc))
  end

  # GET /withdrawals/income_candidates.json?user_id=1&amount=100[&operation_id=5]
  # Open withdrawals matching the amount that no income operation is linked to yet.
  def income_candidates
    amount = begin
      BigDecimal(params[:amount].to_s)
    rescue ArgumentError, TypeError
      nil
    end
    if amount.nil? || amount <= 0
      return render json: { error: 'invalid amount' }, status: :unprocessable_content
    end
    user_id = params[:user_id].presence&.to_i || current_user.id
    @withdrawals = Withdrawal.income_candidates(
      user_id: user_id,
      amount: amount,
      except_operation_id: params[:operation_id].presence&.to_i,
    )
    render :income_candidates
  end

  # POST /withdrawals/check_duplicates.json
  def check_duplicates
    rows = params.require(:rows).map { |r| r.permit(:date, :amount, :note) }
    matches = rows.each_with_index.filter_map do |row, i|
      date = Date.parse(row[:date].to_s) rescue nil
      next unless date
      probable_range = (date - 1.day)..date
      possible_range = (date - 2.days)..date
      amount = row[:amount].to_f
      key = row[:note].present? ? row[:note].to_s.split(/\s+/).select { |w| w.length >= 4 }.max_by(&:length) : nil

      or_parts = []
      or_binds = []

      # Probable: ±€2 + date 0–1 days after existing (no category for withdrawals)
      or_parts << "(date BETWEEN ? AND ? AND ABS(amount - ?) <= 2.00)"
      or_binds.push(probable_range.begin, probable_range.end, amount)

      # Possible: note similarity + ±€2 + date 0–2 days after existing
      if key
        or_parts << "(date BETWEEN ? AND ? AND ABS(amount - ?) <= 2.00 AND note LIKE ?)"
        or_binds.push(possible_range.begin, possible_range.end, amount, "%#{key}%")
      end

      # Possible: exact amount + date 0–2 days after existing
      or_parts << "(date BETWEEN ? AND ? AND amount = ?)"
      or_binds.push(possible_range.begin, possible_range.end, amount)

      results = Withdrawal
        .includes(:user)
        .where([or_parts.join(' OR '), *or_binds])
        .to_a

      match_list = results.map do |wd|
        is_probable = (wd.amount.to_f - amount).abs <= 2.0 && probable_range.cover?(wd.date)
        wd_match(wd, is_probable ? 'probable' : 'possible')
      end

      next if match_list.empty?

      match_list.sort_by! { |m| m[:kind] == 'probable' ? 0 : 1 }

      { index: i, matches: match_list }
    end
    render json: matches
  end

  # POST /withdrawals/check_contextual.json
  def check_contextual
    row = params.require(:row).permit(:date, :amount, :note)
    date = Date.parse(row[:date].to_s) rescue nil
    return render json: [] unless date
    amount = row[:amount].to_f
    key = row[:note].present? ? row[:note].to_s.split(/\s+/).select { |w| w.length >= 4 }.max_by(&:length) : nil

    l3_parts = ["amount = ?"]
    l3_binds = [amount]
    if key
      l3_parts << "note REGEXP ?"
      l3_binds << "[[:<:]]#{Regexp.escape(key)}[[:>:]]"
    end
    exclude_ids = Array(params[:exclude_ids]).map(&:to_i)

    query = Withdrawal.includes(:user)
      .where("YEAR(date) = ? AND MONTH(date) = ? AND (#{l3_parts.join(' OR ')})", date.year, date.month, *l3_binds)
    query = query.where.not(id: exclude_ids) if exclude_ids.any?

    render json: query.to_a.map { |wd| wd_match(wd, 'contextual') }
  end

  # GET /withdrawals/1.json
  def show
  end

  # GET /withdrawals/new
  def new
    @withdrawal = Withdrawal.new
  end

  # GET /withdrawals/1/edit
  def edit
  end

  # POST /withdrawals.json
  def create
    @withdrawal = Withdrawal.new(withdrawal_params)
    @withdrawal.user_id = current_user.id if @api_token
    @withdrawal.user_id ||= current_user.id

    respond_to do |format|
      if @withdrawal.save
        format.json { render :show, status: :created, location: @withdrawal }
      else
        format.json { render json: @withdrawal.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ['conto non trovato'] }, status: :unprocessable_content
  end

  # PATCH/PUT /withdrawals/1.json
  def update
    prm = withdrawal_params
    prm[:user_id] = current_user.id if @api_token
    respond_to do |format|
      if @withdrawal.update(prm)
        format.json { render :show, status: :ok, location: @withdrawal }
      else
        format.json { render json: @withdrawal.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ['conto non trovato'] }, status: :unprocessable_content
  end

  # DELETE /withdrawals/1.json
  def destroy
    @withdrawal.destroy
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private
    # Use callbacks to share common setup or constraints between actions.
    def set_withdrawal
      @withdrawal = Withdrawal.includes(:operations, :account).find(params[:id])
    end

    def wd_match(wd, kind)
      { id: wd.id, amount: wd.amount, date: wd.date, note: wd.note,
        user_name: wd.user&.name, kind: kind }
    end

    # Never trust parameters from the scary internet, only allow the white list through.
    def withdrawal_params
      params.require(:withdrawal).permit(:amount, :date, :note, :user_id, :complete, :archive, :account_id)
    end
end
