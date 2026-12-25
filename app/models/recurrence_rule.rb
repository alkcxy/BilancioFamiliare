# == Schema Information
#
# Table name: recurrence_rules
#
#  id           :integer          not null, primary key
#  operation_id :integer          not null
#  rule         :json             not null
#  active       :boolean          default(TRUE), not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#
class RecurrenceRule < ApplicationRecord
  # The column keeps its legacy name (operation_id) because the ids of the
  # copied operations are preserved in movements; it now points at movements.
  belongs_to :movement, foreign_key: :operation_id, optional: true

  # on MariaDB t.json is LONGTEXT + json_valid check: serialize is what makes
  # the attribute round-trip as JSON through the text column
  serialize :rule, coder: JSON

  validates :rule, presence: true
  validates :operation_id, uniqueness: true

  DEFAULT_HORIZON_MONTHS = 12
  MAX_HORIZON_MONTHS = 60
  WEEKDAY_NAMES = %w[domenica lunedì martedì mercoledì giovedì venerdì sabato].freeze
  WEEKDAY_WITH_ARTICLE = ["la domenica", "il lunedì", "il martedì", "il mercoledì", "il giovedì", "il venerdì", "il sabato"].freeze
  WEEK_ORDINALS = { 1 => "il primo", 2 => "il secondo", 3 => "il terzo", 4 => "il quarto", 5 => "l'ultimo" }.freeze

  # Human-readable Italian summary of the rule frequency, nil when the rule
  # cannot generate occurrences.
  def summary
    r = rule.with_indifferent_access
    interval = r[:interval].to_i
    type = r[:type].to_i
    return nil if interval < 1 || !Repeatable::REPEAT_TYPES.include?(type)

    case type
    when 1
      interval == 1 ? "ogni giorno" : "ogni #{interval} giorni"
    when 2
      name = WEEKDAY_WITH_ARTICLE[r[:wday].to_i] if r[:wday].present?
      return nil if name.nil?

      interval == 1 ? "ogni settimana #{name}" : "ogni #{interval} settimane #{name}"
    when 3
      if r[:day_of_month].present?
        day = r[:day_of_month].to_i
        interval == 1 ? "ogni mese il giorno #{day}" : "ogni #{interval} mesi il giorno #{day}"
      else
        ordinal = WEEK_ORDINALS[r[:week].to_i]
        name = WEEKDAY_NAMES[r[:wday].to_i] if r[:wday].present?
        return nil if ordinal.nil? || name.nil?

        interval == 1 ? "ogni mese #{ordinal} #{name}" : "ogni #{interval} mesi #{ordinal} #{name}"
      end
    end
  end

  # Stops the rule: future occurrences are no longer generated, the movements
  # already realized stay untouched. The master is touched so its cached JSON
  # fragments, which embed the rule state, are invalidated; callers that are
  # already saving the master pass touch_master: false.
  def deactivate!(touch_master: true)
    update!(active: false)
    movement&.touch if touch_master
  end

  # JSON row for the recurrences index: master data, summary, next occurrence,
  # end date and the recurrence group (created, planned and removed dates) in
  # the same shape as the movement detail pages, so the frontend renders both
  # with the same component. Inactive rules and orphaned masters yield no
  # occurrences; occurrences already realized as real movements are listed as
  # siblings, not as planned.
  def facade_json(months: DEFAULT_HORIZON_MONTHS, today: Date.current, realized: nil)
    master = movement
    r = rule.with_indifferent_access
    suppressed = Repeatable.parse_date_list(r[:suppressed])
    realized ||= master ? Movement.realized_occurrence_keys : Set.new
    dates = if active? && master
              Repeatable.occurrence_dates(rule, master.start_date, today + months.months, include_suppressed: true)
            else
              []
            end
    future = dates.select { |d| d > today && !realized.include?([master.id, d]) }
    {
      id: id,
      active: active?,
      kind: master && (master.operation? ? "operation" : "transfer"),
      master: master && Movement.facade_json(master).merge("amount" => master.amount.to_f),
      summary: summary,
      next_occurrence: future.find { |d| !suppressed.include?(d) }&.iso8601,
      end_date: InputParsing.parse_date_strict(r[:last_date])&.iso8601,
      recurrence: master && recurrence_group_json(master, future, suppressed)
    }
  end

  private

  def recurrence_group_json(master, future, suppressed)
    {
      master_id: master.id,
      master_date: master.date&.iso8601,
      siblings: master.realized_movements.sort_by(&:date).map do |m|
        { id: m.id, date: m.date.iso8601, amount: m.amount.to_f, sign: m.sign }
      end,
      planned: future.reject { |d| suppressed.include?(d) }.map do |d|
        { date: d.iso8601, amount: master.amount.to_f, sign: master.sign }
      end,
      suppressed: suppressed.map(&:iso8601).sort
    }
  end
end
