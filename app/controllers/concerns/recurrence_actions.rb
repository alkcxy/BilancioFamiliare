# Shared recurrence member actions (suppress/unsuppress) and helpers for the
# operations and transfers facades. Each controller declares the scope its
# masters are looked up in, so an id of the other kind is never reachable.
module RecurrenceActions
  extend ActiveSupport::Concern

  # POST /:id/suppress.json?date=2027-03-01: hides one planned occurrence of
  # the master's rule. Any valid date is accepted (form preview on the
  # not-yet-saved rule); non-occurrence dates are simply inert.
  def suppress
    with_active_rule_and_date { |master, rule, date| set_suppressed(master, rule, date, add: true) }
  end

  # POST /:id/unsuppress.json?date=2027-03-01: restores a suppressed occurrence.
  def unsuppress
    with_active_rule_and_date { |master, rule, date| set_suppressed(master, rule, date, add: false) }
  end

  private

  # Scope the recurring masters are looked up in: Movement.operations for the
  # operations facade, Movement.transfers for the transfers facade.
  def recurrence_scope
    raise NotImplementedError, "controller must define recurrence_scope"
  end

  def parse_date_param(raw)
    Date.parse(raw.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  # Occurrences of active rules whose date has passed become real movements.
  def materialize_due_occurrences
    Movement.materialize_due!
  end

  # Guard for realize/suppress/unsuppress: yields [master, rule, date] or
  # renders the error. With occurrence_message the date must also be a planned
  # occurrence (strict, for realize); without it any valid date is accepted.
  def with_active_rule_and_date(occurrence_message: nil)
    date = parse_date_param(params[:date])
    return render json: { error: "invalid date" }, status: :unprocessable_content if date.nil?

    master = recurrence_scope.find_by(id: params[:id])
    return render json: { error: "not found" }, status: :not_found if master.nil?

    rule = master.recurrence_rule
    if rule&.active? && (occurrence_message.nil? || master.occurrence_dates(date).include?(date))
      yield master, rule, date
    else
      render json: { error: occurrence_message || "no active recurrence rule" }, status: :unprocessable_content
    end
  end

  def set_suppressed(master, rule, date, add:)
    suppressed = Array(rule.rule["suppressed"])
    iso = date.iso8601
    if add ? !suppressed.include?(iso) : suppressed.include?(iso)
      rule.update!(rule: rule.rule.merge("suppressed" => add ? suppressed + [iso] : suppressed - [iso]))
    end
    master.touch
    render json: { operation_id: master.id, suppressed: rule.reload.rule["suppressed"] }
  end
end
