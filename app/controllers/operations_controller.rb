class OperationsController < ApplicationController
  before_action :authorize
  before_action :set_operation, only: [:show, :edit, :update, :destroy]
  # occurrences of active rules whose date has passed become real operations
  before_action :materialize_due_occurrences, only: [:index, :calendar_month, :calendar_year, :period_summary, :spending_vs_income, :forecast]

  # GET /operations.json?page=1&per_page=30 — paginated list (default 30, max 100 per page)
  def index
    # preload only: no references/joins, so limit/offset/count apply to
    # operations rows, not to joined rows (a has_many join would skew pages)
    @operations = Operation.includes(:type, :user, :account, :recurrence_rule, :realized_operations, withdrawals: :operations).order('operations.date DESC')
    if params[:year]
      @operations.where!(year: params[:year])
    end
    if params[:month]
      @operations.where!(month: params[:month])
    end
    if params[:type_id]
      @operations.where!(type_id: params[:type_id])
    end
    if params[:q]
      key = "%#{params[:q]}%"
      type_ids = Type.where("name like ?", key).select(:id)
      user_ids = User.where("name like ?", key).select(:id)
      @operations.where!("operations.note like :key or operations.amount like :key or operations.type_id in (:t) or operations.user_id in (:u)", key: key, t: type_ids, u: user_ids)
    end
    @operations = paginate_list(@operations)
  end

  def max
    respond_to do |format|
      format.json { render :json => Operation.select("id, year, FROM_UNIXTIME(max(updated_at)) max").group(:year).to_json }
    end
  end

  # GET /operations/spending_vs_income.json
  def spending_vs_income
    respond_to do |format|
      format.json { render json: Operation.spending_vs_income }
    end
  end

  # GET /operations/forecast.json — derived 12-month expense forecast (not saved)
  def forecast
    respond_to do |format|
      format.json { render json: Operation.forecast_12m }
    end
  end

  # GET /operations/period_summary.json?year=2026[&month=6]
  def period_summary
    year_raw = params[:year].to_s
    month_raw = params[:month]
    valid = year_raw.match?(/\A\d{4}\z/) && year_raw.to_i.between?(2000, 2100) &&
            (month_raw.blank? || (month_raw.to_s.match?(/\A\d{1,2}\z/) && month_raw.to_i.between?(1, 12)))
    unless valid
      return render json: { error: 'invalid period' }, status: :unprocessable_content
    end
    year = year_raw.to_i
    month = month_raw.present? ? month_raw.to_i : nil
    respond_to do |format|
      format.json { render json: Operation.period_summary(year: year, month: month) }
    end
  end

  # GET /operations/chart_data.json?years=2025,2026
  def chart_data
    years = params[:years].to_s.split(',').map(&:to_i).uniq.select { |y| y.between?(2000, 2100) }
    if years.empty?
      return render json: { error: 'invalid years' }, status: :unprocessable_content
    end
    type_ids = params[:type_ids].to_s.split(',').map(&:to_i).uniq
    respond_to do |format|
      format.json { render json: Operation.chart_data(years, type_ids: type_ids) }
    end
  end

  # GET /operations/spending_limit_status.json?type_id=1&date=2026-06-12&amount=50&sign=-
  def spending_limit_status
    type = Type.find_by(id: params[:type_id])
    date = begin
      Date.parse(params[:date].to_s)
    rescue ArgumentError, TypeError
      nil
    end
    amount = params[:amount].present? ? params[:amount].to_f : nil
    sign = params[:sign].to_s
    if type.nil? || date.nil? || amount.nil? || !%w[+ -].include?(sign)
      return render json: { error: 'invalid params' }, status: :unprocessable_content
    end
    respond_to do |format|
      format.json { render json: Operation.spending_limit_status(type: type, date: date, amount: amount, sign: sign, exclude_id: params[:exclude_id].presence&.to_i) }
    end
  end

  def calendar_month
    respond_to do |format|
      format.json do
        year = params[:year].to_i
        month = params[:month].to_i
        @operations = Operation.by_month(year, month).includes(:type, :user, :account, :recurrence_rule, :realized_operations, withdrawals: :operations).order(:day).to_a
        @operations = with_planned(@operations, Date.new(year, month, 1), Date.new(year, month, 1).end_of_month, year: year, month: month)
        render :list
      end
    end
  end

  def calendar_year
    respond_to do |format|
      format.json do
        year = params[:year].to_i
        @operations = Operation.where(year: year).includes(:type, :user, :account, :recurrence_rule, :realized_operations, withdrawals: :operations).order(:month).to_a
        @operations = with_planned(@operations, Date.new(year, 1, 1), Date.new(year, 12, 31), year: year)
        render :list
      end
    end
  end

  # GET /operations/1.json
  def show
  end

  # GET /operations/new
  def new
    @operation = Operation.new
  end

  # GET /operations/1/edit
  def edit
  end

  # POST /operations/check_duplicates.json
  def check_duplicates
    rows = params.require(:rows).map { |r| r.permit(:date, :amount, :type_id, :note) }
    matches = rows.each_with_index.filter_map do |row, i|
      date = Date.parse(row[:date].to_s) rescue nil
      next unless date
      probable_range = (date - 1.day)..date
      possible_range = (date - 2.days)..date
      amount = row[:amount].to_f
      key = row[:note].present? ? row[:note].to_s.split(/\s+/).select { |w| w.length >= 4 }.max_by(&:length) : nil

      or_parts = []
      or_binds = []

      # Probable: same category + ±€2 + date 0–1 days after existing
      if row[:type_id].present?
        or_parts << "(date BETWEEN ? AND ? AND type_id = ? AND ABS(amount - ?) <= 2.00)"
        or_binds.push(probable_range.begin, probable_range.end, row[:type_id], amount)
      end

      # Possible: note similarity + ±€2 + date 0–2 days after existing
      if key
        or_parts << "(date BETWEEN ? AND ? AND ABS(amount - ?) <= 2.00 AND note LIKE ?)"
        or_binds.push(possible_range.begin, possible_range.end, amount, "%#{key}%")
      end

      # Possible: same category + ±€2 + date 0–2 days after existing
      if row[:type_id].present?
        or_parts << "(date BETWEEN ? AND ? AND type_id = ? AND ABS(amount - ?) <= 2.00)"
        or_binds.push(possible_range.begin, possible_range.end, row[:type_id], amount)
      end

      # Possible: exact amount + date 0–2 days after existing (no other constraint)
      or_parts << "(date BETWEEN ? AND ? AND amount = ?)"
      or_binds.push(possible_range.begin, possible_range.end, amount)

      results = Operation
        .includes(:type, :user)
        .where([or_parts.join(' OR '), *or_binds])
        .to_a

      match_list = results.map do |op|
        is_probable = row[:type_id].present? &&
          op.type_id == row[:type_id].to_i &&
          (op.amount.to_f - amount).abs <= 2.0 &&
          probable_range.cover?(op.date)
        op_match(op, is_probable ? 'probable' : 'possible')
      end

      next if match_list.empty?

      match_list.sort_by! { |m| m[:kind] == 'probable' ? 0 : 1 }

      { index: i, matches: match_list }
    end
    render json: matches
  end

  # POST /operations/check_contextual.json
  def check_contextual
    row = params.require(:row).permit(:date, :amount, :type_id, :note)
    date = Date.parse(row[:date].to_s) rescue nil
    return render json: [] unless date
    amount = row[:amount].to_f
    key = row[:note].present? ? row[:note].to_s.split(/\s+/).select { |w| w.length >= 4 }.max_by(&:length) : nil

    l3_parts = ["amount = ?"]
    l3_binds = [amount]
    if row[:type_id].present?
      l3_parts << "type_id = ?"
      l3_binds << row[:type_id].to_i
    end
    if key
      l3_parts << "note REGEXP ?"
      l3_binds << "[[:<:]]#{Regexp.escape(key)}[[:>:]]"
    end
    exclude_ids = Array(params[:exclude_ids]).map(&:to_i)

    query = Operation.includes(:type, :user)
      .where("year = ? AND month = ? AND (#{l3_parts.join(' OR ')})", date.year, date.month, *l3_binds)
    query = query.where.not(id: exclude_ids) if exclude_ids.any?

    render json: query.to_a.map { |op| op_match(op, 'contextual') }
  end

  # POST /operations/extract.json
  def extract
    file = params.require(:file)
    base64_data = Base64.strict_encode64(file.read)
    type_names = Type.pluck(:name)
    prompt = extract_prompt(type_names, CategorizationHistory.mapping, CategorizationHistory.patterns)
    raw = AiProvider.current.extract_transactions(base64_data, file.content_type, prompt)
    transactions = JSON.parse(raw)
    render json: transactions
  rescue => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # POST /operations/bulk.json
  def bulk
    ops_params = params.require(:operations).map do |op|
      op.permit(:date, :sign, :amount, :type_id, :user_id, :account_id, :note, :raw_note)
    end

    created = []
    ActiveRecord::Base.transaction do
      ops_params.each do |op|
        record = Operation.new(op)
        unless record.save
          render json: { errors: record.errors.full_messages }, status: :unprocessable_content
          raise ActiveRecord::Rollback
        end
        created << record
      end
    end

    return if performed?

    created.map(&:year).uniq.each do |year|
      ActionCable.server.broadcast 'operations', { method: 'bulk_create', year: year, max: Operation.where(year: year).maximum(:updated_at).to_i }
    end

    render json: {
      created: created.size,
      operations: created.map { |op|
        op.as_json(only: [:id, :date, :note, :amount, :sign, :account_id],
                   include: { type: { only: [:name] }, user: { only: [:name] } })
          .merge('withdrawal_ids' => op.reload.withdrawal_ids)
      }
    }, status: :created
  end

  # POST /operations/:id/realize.json?date=2027-03-01
  # Turns a planned occurrence of the master's recurrence rule into a real operation.
  def realize
    date = begin
      Date.parse(params[:date].to_s)
    rescue ArgumentError, TypeError
      nil
    end
    return render json: { error: 'invalid date' }, status: :unprocessable_content if date.nil?
    master = Operation.find_by(id: params[:id])
    return render json: { error: 'not found' }, status: :not_found if master.nil?
    rule = master.recurrence_rule
    unless rule&.active? && master.occurrence_dates(date).include?(date)
      return render json: { error: 'date is not a planned occurrence of this operation' }, status: :unprocessable_content
    end
    @operation = Operation.new(
      note: master.note, raw_note: master.raw_note, sign: master.sign, amount: master.amount,
      type_id: master.type_id, user_id: master.user_id, account_id: master.account_id,
      date: date, source_operation_id: master.id
    )
    respond_to do |format|
      if @operation.save
        operation = @operation.as_json(include: { type: { only: [:id, :name, :spending_roof, :spending_limit] }, user: { only: [:id, :name]}, account: { only: [:id, :name, :iban, :kind] } })
        ActionCable.server.broadcast 'operations', { message: operation.merge("has_recurrence_rule" => @operation.recurrence_rule.present?), method: "create", max: @operation.updated_at.to_i, year: @operation.year }
        format.json { render :show, status: :created, location: @operation }
      else
        format.json { render json: @operation.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::RecordNotFound
    render json: { withdrawal_ids: ['prelievo non trovato'] }, status: :unprocessable_content
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ['conto non trovato'] }, status: :unprocessable_content
  end

  # POST /operations/:id/suppress.json?date=2027-03-01
  # Hides one planned occurrence of the master's rule (stored in the rule's suppressed list).
  def suppress
    date = begin
      Date.parse(params[:date].to_s)
    rescue ArgumentError, TypeError
      nil
    end
    return render json: { error: 'invalid date' }, status: :unprocessable_content if date.nil?
    master = Operation.find_by(id: params[:id])
    return render json: { error: 'not found' }, status: :not_found if master.nil?
    rule = master.recurrence_rule
    # any valid date is accepted: the form preview suppresses dates of the
    # not-yet-saved rule, and non-occurrence dates are simply inert
    unless rule&.active?
      return render json: { error: 'no active recurrence rule' }, status: :unprocessable_content
    end
    suppressed = Array(rule.rule['suppressed'])
    unless suppressed.include?(date.iso8601)
      rule.update!(rule: rule.rule.merge('suppressed' => suppressed + [date.iso8601]))
    end
    master.touch
    render json: { operation_id: master.id, suppressed: rule.reload.rule['suppressed'] }
  end

  # POST /operations/:id/unsuppress.json?date=2027-03-01
  # Restores a suppressed planned occurrence of the master's rule.
  def unsuppress
    date = begin
      Date.parse(params[:date].to_s)
    rescue ArgumentError, TypeError
      nil
    end
    return render json: { error: 'invalid date' }, status: :unprocessable_content if date.nil?
    master = Operation.find_by(id: params[:id])
    return render json: { error: 'not found' }, status: :not_found if master.nil?
    rule = master.recurrence_rule
    # any valid date is accepted: the form preview acts on the not-yet-saved rule
    unless rule&.active?
      return render json: { error: 'no active recurrence rule' }, status: :unprocessable_content
    end
    suppressed = Array(rule.rule['suppressed'])
    if suppressed.include?(date.iso8601)
      rule.update!(rule: rule.rule.merge('suppressed' => suppressed - [date.iso8601]))
    end
    master.touch
    render json: { operation_id: master.id, suppressed: rule.reload.rule['suppressed'] }
  end

  # POST /operations.json
  def create
    prm = operation_params
    if prm[:source_operation_id].present?
      master = Operation.find_by(id: prm[:source_operation_id])
      date = begin
        Date.parse(prm[:date].to_s)
      rescue ArgumentError, TypeError
        nil
      end
      unless master&.planned_occurrence?(date)
        return render json: { source_operation_id: ['data non valida per la ricorrenza di questa operazione'] }, status: :unprocessable_content
      end
    end
    @operation = Operation.new(prm)
    respond_to do |format|
      if @operation.save
        operation = @operation.as_json(include: { type: { only: [:id, :name, :spending_roof, :spending_limit] }, user: { only: [:id, :name]}, account: { only: [:id, :name, :iban, :kind] } })
        ActionCable.server.broadcast 'operations', { message: operation.merge("has_recurrence_rule" => @operation.recurrence_rule.present?), method: "create", max: @operation.updated_at.to_i, year: @operation.year }
        format.json { render :show, status: :created, location: @operation }
      else
        format.json { render json: @operation.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::RecordNotFound
    # has_many :through ids writer raises when a withdrawal id does not exist
    render json: { withdrawal_ids: ['prelievo non trovato'] }, status: :unprocessable_content
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ['conto non trovato'] }, status: :unprocessable_content
  end

  # PATCH/PUT /operations/1.json
  def update
    prm = operation_params
    prm[:user_id] = current_user.id if @api_token
    respond_to do |format|
      if @operation.update(prm)
        operation = @operation.as_json(include: { type: { only: [:id, :name, :spending_roof, :spending_limit] }, user: { only: [:id, :name]}, account: { only: [:id, :name, :iban, :kind] } })
        ActionCable.server.broadcast 'operations', { message: operation.merge("has_recurrence_rule" => @operation.recurrence_rule.present?), method: "update", max: @operation.updated_at.to_i, year: @operation.year }
        format.json { render :show, status: :ok, location: @operation }
      else
        format.json { render json: @operation.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::RecordNotFound
    render json: { withdrawal_ids: ['prelievo non trovato'] }, status: :unprocessable_content
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ['conto non trovato'] }, status: :unprocessable_content
  end

  # DELETE /operations/1.json
  def destroy
    @operation.destroy
    operation = @operation.as_json(include: { type: { only: :name }, user: { only: :name} })
    last_operation = Operation.where(year: @operation.year).last
    max = if last_operation
            last_operation.update(updated_at: Time.now)
            last_operation.updated_at.to_i
          else
            # the year is now empty: still broadcast so clients drop the row
            Time.now.to_i
          end
    ActionCable.server.broadcast 'operations', { message: operation, method: "destroy", max: max, year: @operation.year }
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private
    # Use callbacks to share common setup or constraints between actions.
    def set_operation
      @operation = Operation.includes(:account, withdrawals: :operations).find(params[:id])
    end

    def extract_prompt(type_names, history = {}, patterns = {})
      types_list = type_names.map { |n| "  - #{n}" }.join("\n")
      history_section = if history.any?
        lines = history.map { |description, type_name| "  - #{description.to_json} -> #{type_name.to_json}" }.join("\n")
        <<~HISTORY

          Known categorizations from past operations (original statement description -> category).
          When the transaction description matches one of these, use the given category; an exact match
          (ignoring case and spacing) always takes precedence over a similar one. Similar means the same merchant
          or context with small differences (numbers, city, card digits, extra words).
          Only if nothing matches, infer from the description alone against the category list.
          Past choices take precedence over your own inference.
          #{lines}
        HISTORY
      else
        ''
      end
      patterns_section = if patterns.any?
        lines = patterns.map { |token, type_name| "  - #{token.to_json} -> #{type_name.to_json}" }.join("\n")
        <<~PATTERNS

          Known merchant patterns from past operations: when a transaction note contains one of these words,
          the given category is usually the right one.
          #{lines}
        PATTERNS
      else
        ''
      end
      <<~PROMPT
        Extract all financial transactions from this bank statement image or document.
        Return ONLY a JSON array, no explanation, no markdown fences.
        Each element must have exactly these fields:
        - "date": string in YYYY-MM-DD format
        - "note": string, the full original transaction description from the statement (max 200 chars, do not truncate the merchant name)
        - "amount": string, positive number without currency symbol (e.g. "42.50")
        - "sign": "+" for income/credit, "-" for expense/debit
        - "kind": classify each row as exactly one of:
            "operation"  — regular income or expense
            "withdrawal" — cash withdrawal from ATM or bank teller
            "skip"       — internal transfer between own accounts, account balance rows, bank fees
        - "type_name": for kind="operation" only, the single best-matching category from the list
          below (use the exact name as written), or null if nothing fits:
        #{types_list}
        #{history_section}
        #{patterns_section}

        Rules:
        - For kind="skip": include the row in the output with kind="skip", type_name null.
        - For kind="withdrawal": sign must be "-", type_name must be null.
        - For kind="operation": infer sign from context (debits are "-", credits are "+").
        - If no known categorization matches, infer type_name from the description alone, or null if nothing fits.

        Example: [{"date":"2024-01-15","note":"Esselunga","amount":"42.50","sign":"-","kind":"operation","type_name":"Spesa alimentare"}]
      PROMPT
    end

    def op_match(op, kind)
      { id: op.id, amount: op.amount, date: op.date, note: op.note,
        sign: op.sign, type_name: op.type&.name, user_name: op.user&.name, kind: kind }
    end

    def materialize_due_occurrences
      Operation.materialize_due!
    end

    # Future periods also list the virtual planned occurrences (flagged planned).
    def with_planned(operations, from, to, year:, month: nil)
      today = Date.current
      future = month ? (year > today.year || (year == today.year && month > today.month)) : year > today.year
      return operations unless future
      (operations + Operation.planned_occurrences(from_date: from, to_date: to)).sort_by { |o| [o.date, o.id || 0] }
    end

    # Never trust parameters from the scary internet, only allow the white list through.
    def operation_params
      params.require(:operation).permit(:note, :raw_note, :date, :sign, :amount, :type_id, :user_id, :account_id, :repeat, :interval_repeat, :type_repeat, :week_repeat, :wday_repeat, :last_date_repeat, :day_of_month_repeat, :source_operation_id, withdrawal_ids: [])
    end
end
