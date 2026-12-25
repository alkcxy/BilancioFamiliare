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
    rules = RecurrenceRule.joins(:movement).includes(movement: %i[type user from_account to_account]).order(:id)
    render json: rules.map { |rule| rule.facade_json(months: months, realized: realized) }
  end

  # POST /recurrences/:id/deactivate.json — stops the rule: future occurrences
  # are no longer generated. Already realized movements are untouched.
  def deactivate
    rule = RecurrenceRule.find_by(id: params[:id])
    return render json: { error: "not found" }, status: :not_found if rule.nil?

    if rule.active?
      rule.update!(active: false)
      # the master's cached JSON fragments embed the rule state
      rule.movement&.touch
    end
    render json: rule.facade_json
  end

  private

  def parse_months
    raw = params[:months].to_s
    return RecurrenceRule::DEFAULT_HORIZON_MONTHS if raw.blank?

    months = Integer(raw, exception: false)
    return nil if months.nil? || months < 1 || months > RecurrenceRule::MAX_HORIZON_MONTHS

    months
  end
end
