class RecurrencesController < ApplicationController
  before_action :authorize
  before_action -> { Movement.materialize_due! }, only: %i[index]

  # GET /recurrences.json?months=12 — every rule (active and inactive) with its
  # master, summary, next occurrence and the planned occurrences within the
  # horizon. Due occurrences are materialized first, like the other read endpoints.
  # Rules whose master no longer exists are skipped: they generate nothing.
  def index
    months = parse_months
    return render json: { error: "invalid months" }, status: :unprocessable_content if months.nil?

    realized = Movement.realized_occurrence_keys
    rules = RecurrenceRule.joins(:movement).includes(movement: %i[type user from_account to_account realized_movements]).order(:id)
    render json: rules.map { |rule| rule.facade_json(months: months, realized: realized) }
  end

  # POST /recurrences/:id/deactivate.json — stops the rule: future occurrences
  # are no longer generated. Already realized movements are untouched.
  def deactivate
    rule = RecurrenceRule.find_by(id: params[:id])
    return render json: { error: "not found" }, status: :not_found if rule.nil?

    rule.deactivate! if rule.active?
    render json: rule.facade_json
  end

  # PATCH /recurrences/:id.json — updates the rule parameters keeping the
  # suppressed dates. repeat=0 deactivates the rule, like the deactivate action.
  def update
    rule = RecurrenceRule.find_by(id: params[:id])
    return render json: { error: "not found" }, status: :not_found if rule.nil?

    if params[:repeat].to_s == "0"
      rule.deactivate! if rule.active?
      return render json: rule.facade_json
    end

    new_rule, error = validated_rule_params
    return render json: { error: error }, status: :unprocessable_content if error

    rule.update_parameters!(new_rule)
    Movement.materialize_due!
    render json: rule.facade_json
  end

  private

  # Builds the replacement rule hash from the params, or [nil, error]. Keys that
  # do not apply to the type are nil so a shape switch clears the stale ones;
  # the suppressed dates survive the merge in RecurrenceRule#update_parameters!.
  def validated_rule_params
    interval = Integer(params[:interval].to_s, exception: false)
    type = Integer(params[:type].to_s, exception: false)
    return [nil, "intervallo o tipo non validi"] if interval.nil? || interval < 1 || !Repeatable::REPEAT_TYPES.include?(type)

    new_rule = { "interval" => interval, "type" => type, "week" => nil, "wday" => nil, "day_of_month" => nil, "last_date" => nil }

    case type
    when 2
      wday = Integer(params[:wday].to_s, exception: false)
      return [nil, "giorno della settimana non valido"] unless wday&.between?(0, 6)

      new_rule["wday"] = wday
    when 3
      if params[:day_of_month].present?
        day = Integer(params[:day_of_month].to_s, exception: false)
        return [nil, "giorno del mese non valido"] unless day&.between?(1, 31)

        new_rule["day_of_month"] = day
      else
        week = Integer(params[:week].to_s, exception: false)
        wday = Integer(params[:wday].to_s, exception: false)
        return [nil, "settimana o giorno della settimana non validi"] unless week&.between?(1, 5) && wday&.between?(0, 6)

        new_rule["week"] = week
        new_rule["wday"] = wday
      end
    end

    if params[:last_date].present?
      last_date = InputParsing.parse_date_strict(params[:last_date])
      return [nil, "data di fine non valida"] if last_date.nil?

      new_rule["last_date"] = last_date.iso8601
    end

    amount, amount_error = validated_amount_param
    return [nil, amount_error] if amount_error

    new_rule["amount"] = amount
    [new_rule, nil]
  end

  # [Float or nil, error]: a blank amount clears the override like the other
  # keys, an invalid one is rejected. The stored JSON keeps a numeric amount;
  # the grammar (format, positivity, column limit) lives in the model.
  def validated_amount_param
    return [nil, nil] if params[:amount].blank?

    amount = RecurrenceRule.parse_amount_override(params[:amount])
    return [nil, "importo non valido"] if amount.nil?

    [amount.to_f, nil]
  end

  def parse_months
    raw = params[:months].to_s
    return RecurrenceRule::DEFAULT_HORIZON_MONTHS if raw.blank?

    months = Integer(raw, exception: false)
    return nil if months.nil? || months < 1 || months > RecurrenceRule::MAX_HORIZON_MONTHS

    months
  end
end
