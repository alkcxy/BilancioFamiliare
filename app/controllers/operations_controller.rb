class OperationsController < ApplicationController
  include RecurrenceActions

  before_action :authorize
  before_action :set_operation, only: %i[show edit update destroy]
  # occurrences of active rules whose date has passed become real movements
  before_action :materialize_due_occurrences, only: %i[index calendar_month calendar_year period_summary spending_vs_income forecast]

  # GET /operations.json?page=1&per_page=30 — paginated list (default 30, max 100 per page)
  def index
    # preload only: no references/joins, so limit/offset/count apply to
    # movements rows, not to joined rows (a has_many join would skew pages)
    @operations = Movement.operations.includes(:type, :user, :from_account, :to_account, :recurrence_rule, :realized_movements).order("movements.date DESC")
    @operations.where!(year: params[:year]) if params[:year]
    @operations.where!(month: params[:month]) if params[:month]
    @operations.where!(type_id: params[:type_id]) if params[:type_id]
    if params[:q]
      key = "%#{params[:q]}%"
      type_ids = Type.where("name like ?", key).select(:id)
      user_ids = User.where("name like ?", key).select(:id)
      @operations.where!("movements.note like :key or movements.amount like :key or movements.type_id in (:t) or movements.user_id in (:u)", key: key,
                                                                                                                                             t: type_ids, u: user_ids)
    end
    @operations = paginate_list(@operations)
  end

  def max
    respond_to do |format|
      format.json { render json: cached_json(["operations-max", Movement.cache_stamp]) { Movement.select("id, year, CAST(UNIX_TIMESTAMP(max(updated_at)) AS UNSIGNED) max").group(:year).to_json } }
    end
  end

  # GET /operations/spending_vs_income.json
  def spending_vs_income
    respond_to do |format|
      format.json { render json: cached_json(["spending-vs-income", Movement.cache_stamp, Type.cache_stamp, User.cache_stamp, RecurrenceRule.cache_stamp]) { Movement.spending_vs_income } }
    end
  end

  # GET /operations/forecast.json — derived 12-month expense forecast (not saved)
  def forecast
    respond_to do |format|
      format.json { render json: Movement.forecast_12m }
    end
  end

  # GET /operations/period_summary.json?year=2026[&month=6]
  def period_summary
    year_raw = params[:year].to_s
    month_raw = params[:month]
    valid = year_raw.match?(/\A\d{4}\z/) && year_raw.to_i.between?(2000, 2100) &&
            (month_raw.blank? || (month_raw.to_s.match?(/\A\d{1,2}\z/) && month_raw.to_i.between?(1, 12)))
    return render json: { error: "invalid period" }, status: :unprocessable_content unless valid

    year = year_raw.to_i
    month = month_raw.present? ? month_raw.to_i : nil
    respond_to do |format|
      format.json { render json: cached_json(["period-summary", year, month, Movement.cache_stamp_for(year), Type.cache_stamp, User.cache_stamp, RecurrenceRule.cache_stamp]) { Movement.period_summary(year: year, month: month) } }
    end
  end

  # GET /operations/chart_data.json?years=2025,2026
  def chart_data
    years = params[:years].to_s.split(",").map(&:to_i).uniq.select { |y| y.between?(2000, 2100) }
    return render json: { error: "invalid years" }, status: :unprocessable_content if years.empty?

    type_ids = params[:type_ids].to_s.split(",").map(&:to_i).uniq
    month = params[:month].to_i
    month = nil unless month.between?(1, 12)
    uncategorized = ActiveModel::Type::Boolean.new.cast(params[:uncategorized])
    respond_to do |format|
      format.json { render json: cached_json(["chart-data", years.sort, type_ids.sort, month, uncategorized, Movement.where(year: years).cache_stamp, Type.cache_stamp, User.cache_stamp]) { Movement.chart_data(years, type_ids: type_ids, month: month, uncategorized: uncategorized) } }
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
    return render json: { error: "invalid params" }, status: :unprocessable_content if type.nil? || date.nil? || amount.nil? || !%w[+ -].include?(sign)

    # Transfer forms pass the sides: the cash direction, and so the limit
    # check, is decided here with the statistics precedence instead of being
    # mirrored in the frontend. Without sides the sign decides, as before.
    sides_given = params[:from_account_id].present? || params[:to_account_id].present?
    direction = if sides_given
                  Movement.new(
                    from_account: Account.find_by(id: params[:from_account_id]),
                    to_account: Account.find_by(id: params[:to_account_id]),
                    sign: sign
                  ).direction
                else
                  sign == "-" ? "cost" : "income"
                end

    respond_to do |format|
      format.json do
        render json: cached_json(["spending-limit-status", type.id, type.updated_at.to_f, date, amount, sign, params[:exclude_id].presence&.to_i, direction, Movement.cache_stamp_for(date.year), User.cache_stamp]) {
          Movement.spending_limit_status(type: type, date: date, amount: amount, exclude_id: params[:exclude_id].presence&.to_i, direction: direction).merge(direction: direction)
        }
      end
    end
  end

  def calendar_month
    respond_to do |format|
      format.json do
        year = params[:year].to_i
        month = params[:month].to_i
        if (1..12).cover?(month)
          @operations = Movement.operations.by_month(year, month).includes(:type, :user, :from_account, :to_account, :recurrence_rule, :realized_movements).order(:day).to_a
          @operations = with_planned(@operations, Date.new(year, month, 1), Date.new(year, month, 1).end_of_month, year: year, month: month)
          render :list
        else
          render json: []
        end
      end
    end
  end

  def calendar_year
    respond_to do |format|
      format.json do
        year = params[:year].to_i
        @operations = Movement.operations.where(year: year).includes(:type, :user, :from_account, :to_account, :recurrence_rule, :realized_movements).order(:month).to_a
        @operations = with_planned(@operations, Date.new(year, 1, 1), Date.new(year, 12, 31), year: year)
        render :list
      end
    end
  end

  # GET /operations/1.json
  def show; end

  # GET /operations/new
  def new
    @operation = Movement.new
  end

  # GET /operations/1/edit
  def edit; end

  # POST /operations/check_duplicates.json
  def check_duplicates
    rows = params.require(:rows).map { |r| r.permit(:date, :amount, :type_id, :note) }
    matches = rows.each_with_index.filter_map do |row, i|
      date = begin
        Date.parse(row[:date].to_s)
      rescue StandardError
        nil
      end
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

      results = Movement.operations
                        .includes(:type, :user)
                        .where([or_parts.join(" OR "), *or_binds])
                        .to_a

      match_list = results.map do |op|
        is_probable = row[:type_id].present? &&
                      op.type_id == row[:type_id].to_i &&
                      (op.amount.to_f - amount).abs <= 2.0 &&
                      probable_range.cover?(op.date)
        op_match(op, is_probable ? "probable" : "possible")
      end

      next if match_list.empty?

      match_list.sort_by! { |m| m[:kind] == "probable" ? 0 : 1 }

      { index: i, matches: match_list }
    end
    render json: matches
  end

  # POST /operations/check_contextual.json
  def check_contextual
    row = params.require(:row).permit(:date, :amount, :type_id, :note)
    date = begin
      Date.parse(row[:date].to_s)
    rescue StandardError
      nil
    end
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

    query = Movement.operations.includes(:type, :user)
                    .where("year = ? AND month = ? AND (#{l3_parts.join(' OR ')})", date.year, date.month, *l3_binds)
    query = query.where.not(id: exclude_ids) if exclude_ids.any?

    render json: query.to_a.map { |op| op_match(op, "contextual") }
  end

  # POST /operations/extract.json
  def extract
    file = params.require(:file)
    base64_data = Base64.strict_encode64(file.read)
    type_names = Type.pluck(:name)
    accounts = Account.order(:name).to_a
    statement_account = accounts.find { |a| a.id == params[:account_id].to_i } if params[:account_id].present?
    prompt = extract_prompt(type_names, CategorizationHistory.mapping, CategorizationHistory.patterns,
                            accounts, statement_account)
    raw = AiProvider.current.extract_transactions(base64_data, file.content_type, prompt)
    Rails.logger.debug("[extract] raw AI response (#{raw.length} chars): #{raw[0, 600]}")
    transactions = JSON.parse(raw)
    render json: Array(transactions).map { |t| normalize_extracted_row(t, accounts, statement_account) }
  rescue StandardError => e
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
        record = Movement.new(movement_params(op))
        if record.account_id.present? && op[:sign].blank?
          render json: { errors: ["Sign non deve essere lasciato in bianco"] }, status: :unprocessable_content
          raise ActiveRecord::Rollback
        end
        unless record.save
          render json: { errors: record.errors.full_messages }, status: :unprocessable_content
          raise ActiveRecord::Rollback
        end
        created << record
      end
    end

    return if performed?

    created.map(&:year).uniq.each do |year|
      ActionCable.server.broadcast "operations", { method: "bulk_create", year: year, max: Movement.where(year: year).maximum(:updated_at).to_i }
    end

    render json: {
      created: created.size,
      operations: created.map do |op|
        op.as_json(only: %i[id date note amount], include: { type: { only: [:name] }, user: { only: [:name] } })
          .merge("sign" => op.sign, "account_id" => op.account_id)
      end
    }, status: :created
  end

  # POST /operations/:id/realize.json?date=2027-03-01
  # Turns a planned occurrence of the master's recurrence rule into a real movement.
  def realize
    with_active_rule_and_date(occurrence_message: "date is not a planned occurrence of this operation") do |master, _rule, date|
      @operation = Movement.build_occurrence(master, date)
      respond_to do |format|
        if @operation.save
          Movement.broadcast_change(@operation, "create")
          format.json { render :show, status: :created, location: operation_url(@operation.id, format: :json) }
        else
          format.json { render json: @operation.errors, status: :unprocessable_content }
        end
      end
    end
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ["conto non trovato"] }, status: :unprocessable_content
  end

  # POST /operations.json
  def create
    prm = operation_params
    if prm[:source_operation_id].present?
      master = Movement.operations.find_by(id: prm[:source_operation_id])
      date = parse_date_param(prm[:date])
      return render json: { source_operation_id: ["data non valida per la ricorrenza di questa operazione"] }, status: :unprocessable_content unless master&.planned_occurrence?(date)
    end
    @operation = Movement.new(movement_params(prm))
    return render json: { sign: ["non deve essere lasciato in bianco"] }, status: :unprocessable_content if @operation.account_id.present? && prm[:sign].blank?

    respond_to do |format|
      if @operation.save
        Movement.broadcast_change(@operation, "create")
        format.json { render :show, status: :created, location: operation_url(@operation.id, format: :json) }
      else
        format.json { render json: @operation.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::RecordNotFound
    render json: { error: "not found" }, status: :not_found
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ["conto non trovato"] }, status: :unprocessable_content
  end

  # PATCH/PUT /operations/1.json
  def update
    prm = operation_params
    respond_to do |format|
      if @operation.update(movement_params(prm, movement: @operation))
        Movement.broadcast_change(@operation, "update")
        format.json { render :show, status: :ok, location: operation_url(@operation.id, format: :json) }
      else
        format.json { render json: @operation.errors, status: :unprocessable_content }
      end
    end
  rescue ActiveRecord::RecordNotFound
    render json: { error: "not found" }, status: :not_found
  rescue ActiveRecord::InvalidForeignKey
    render json: { account_id: ["conto non trovato"] }, status: :unprocessable_content
  end

  # DELETE /operations/1.json
  def destroy
    @operation.destroy
    operation = Movement.facade_json(@operation)
    last_operation = Movement.operations.where(year: @operation.year).last
    max = if last_operation
            last_operation.update(updated_at: Time.now)
            last_operation.updated_at.to_i
          else
            # the year is now empty: still broadcast so clients drop the row
            Time.now.to_i
          end
    ActionCable.server.broadcast "operations", { message: operation, method: "destroy", max: max, year: @operation.year }
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private

  def cached_json(key, &block)
    Rails.cache.fetch(key, expires_in: 7.days, &block)
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_operation
    @operation = Movement.operations.includes(:type, :user, :from_account, :to_account).find(params[:id])
  end

  # Normalize every row to the full shape, with null for unreadable values.
  # Direction lives in from_account/to_account (own-account names or null);
  # an embedded amount sign is only a fallback when both sides are missing.
  def normalize_extracted_row(t, accounts, statement_account)
    row = t.is_a?(Hash) ? t : {}
    date = begin
      Date.parse(row["date"].to_s).iso8601
    rescue ArgumentError, TypeError
      nil
    end
    amount = nil
    embedded_sign = nil
    raw_amount = row["amount"].presence
    if raw_amount
      candidate = raw_amount.to_s.gsub(/[€$]|EUR/iu, "").gsub(/\s/, "").tr(",", ".")
      if candidate.start_with?("-", "+")
        embedded_sign = candidate.start_with?("-") ? "-" : "+"
        candidate = candidate[1..]
      end
      amount = candidate if Float(candidate, exception: false)
    end
    kind = %w[operation transfer skip].include?(row["kind"]) ? row["kind"] : "operation"
    from_account = match_account_name(row["from_account"], accounts)
    to_account = match_account_name(row["to_account"], accounts)
    if kind != "skip" && from_account.nil? && to_account.nil? && statement_account && embedded_sign
      from_account = statement_account.name if embedded_sign == "-"
      to_account = statement_account.name if embedded_sign == "+"
    end
    {
      date: date,
      note: row["note"].to_s,
      amount: amount,
      from_account: from_account,
      to_account: to_account,
      kind: kind,
      type_name: row["type_name"].presence
    }
  end

  def match_account_name(value, accounts)
    name = value.to_s.strip
    return nil if name.empty?

    accounts.find { |a| a.name.casecmp?(name) }&.name
  end

  def extract_prompt(type_names, history = {}, patterns = {}, accounts = [], statement_account = nil)
    types_list = type_names.map { |n| "  - #{n}" }.join("\n")
    accounts_list = accounts.map { |a| "  - #{a.name}" }.join("\n")
    statement_section = if statement_account
                          "The statement account is \"#{statement_account.name}\"."
                        else
                          "The statement account is not known: identify it from the document header among the listed accounts; if it cannot be identified, fill from_account/to_account only when the row itself clearly names own accounts, otherwise null."
                        end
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
                        ""
                      end
    patterns_section = if patterns.any?
                         lines = patterns.map { |token, type_name| "  - #{token.to_json} -> #{type_name.to_json}" }.join("\n")
                         <<~PATTERNS

                           Known merchant patterns from past operations: when a transaction note contains one of these words,
                           the given category is usually the right one.
                           #{lines}
                         PATTERNS
                       else
                         ""
                       end
    <<~PROMPT
      Extract all financial transactions from this bank statement image or document.
      Return ONLY a JSON array, no explanation, no markdown fences.
      Each element must have exactly these fields:
      - "date": string in YYYY-MM-DD format
      - "note": string, the full original transaction description from the statement (max 200 chars, do not truncate the merchant name)
      - "amount": string, positive number without currency symbol (e.g. "42.50"): the direction is expressed only through from_account and to_account, never through a sign in the amount
      - "from_account": exact name from the account list below of the own account the money LEAVES, or null
      - "to_account": exact name from the account list below of the own account the money ENTERS, or null
      - "kind": classify each row as exactly one of:
          "operation"  — money enters or leaves the statement account (expense or income)
          "transfer"   — money moves between two own accounts: both from_account and to_account filled with names from the list
          "skip"       — balance rows, bank fees, cash adjustments (interest, corrections): rows that are not money moving in or out of an account
      - "type_name": for kind="operation" only, the single best-matching category from the list
        below (use the exact name as written), or null if nothing fits:
      #{types_list}
      Own accounts (use these exact names, never invent others):
      #{accounts_list}
      #{statement_section}
      #{history_section}
      #{patterns_section}

      Rules:
      - Every element must include ALL the fields listed above. When a value is unreadable or absent
        in the document, use null for that field: never omit a field, never invent a value.
      - Expense: from_account is the statement account, to_account is null (the money goes to an external party).
      - Income: to_account is the statement account, from_account is null (the money comes from an external party).
      - Transfer between own accounts: both from_account and to_account are filled with exact names from the list.
      - Never invent account names: use only the exact names from the list above, otherwise null.
      - Dates in the document are DD.MM.YYYY (day first): 01.12.2026 means 1 December 2026 and must
        become "2026-12-01". Keep the same day, month and year when converting; do not swap day and
        month. If only day and month are shown, infer the year from the statement period.
        If a date cannot be determined at all, use null.
      - Copy the note verbatim from the transaction description column only: do not add card circuits,
        category words or the value date (Valuta) that appear in other columns.
      - Amounts: always positive; use null when the amount is unreadable; never guess an amount.
      - Extract every transaction row of the document, including the last pages: do not stop early.
      - For kind="skip": include the row in the output with kind="skip", type_name null, from_account null, to_account null.
      - If no known categorization matches, infer type_name from the description alone, or null if nothing fits.

      Example: [{"date":"2024-01-15","note":"Esselunga","amount":"42.50","from_account":"Conto UniCredit","to_account":null,"kind":"operation","type_name":"Spesa alimentare"},{"date":"2024-01-16","note":"Bonifico Moneyfarm","amount":"350.00","from_account":"Conto UniCredit","to_account":"Moneyfarm","kind":"transfer","type_name":null}]
    PROMPT
  end

  def op_match(op, kind)
    { id: op.id, amount: op.amount, date: op.date, note: op.note,
      sign: op.sign, type_name: op.type&.name, user_name: op.user&.name, kind: kind }
  end

  # Recurrence member actions look masters up among operation-kind movements.
  def recurrence_scope
    Movement.operations
  end

  # Maps the operation form params (sign + account_id) onto the movement sides:
  # "-" exits from the account, "+" enters it, a blank account is an orphan
  # movement that keeps the stored sign. source_operation_id becomes
  # source_movement_id. Repeat params pass through the Repeatable accessors.
  def movement_params(prm, movement: nil)
    attrs = prm.to_h.with_indifferent_access
    attrs[:source_movement_id] = attrs.delete(:source_operation_id) if attrs.key?(:source_operation_id)
    return attrs unless attrs.key?(:account_id) || attrs.key?(:sign)

    account_id = attrs.key?(:account_id) ? attrs[:account_id].presence : movement&.account_id
    # an explicit null sign falls back to the current one, never to a debit
    sign = attrs[:sign].presence || movement&.sign
    attrs.delete(:account_id)
    attrs[:from_account_id], attrs[:to_account_id], attrs[:sign] = Movement.sides_for(sign, account_id)
    attrs
  end

  # Future periods also list the virtual planned occurrences (flagged planned).
  # Planned occurrences of transfer-kind masters stay out of this calendar.
  def with_planned(operations, from, to, year:, month: nil)
    return operations unless Movement.future_period?(year, month)

    planned = Movement.planned_occurrences(from_date: from, to_date: to).select(&:operation?)
    (operations + planned).sort_by { |o| [o.date, o.id || 0] }
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def operation_params
    params.require(:operation).permit(:note, :raw_note, :date, :sign, :amount, :type_id, :user_id, :account_id, :repeat, :interval_repeat, :type_repeat,
                                      :week_repeat, :wday_repeat, :last_date_repeat, :day_of_month_repeat, :source_operation_id, suppressed_dates: [])
  end
end
