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

  # JSON row for the recurrences index: master data, summary, next occurrence,
  # end date, suppressed dates and the planned occurrences within the horizon.
  # Inactive rules and orphaned masters yield no occurrences; occurrences
  # already realized as real movements are not planned anymore.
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
      master: master && master_json(master),
      summary: summary,
      next_occurrence: future.find { |d| !suppressed.include?(d) }&.iso8601,
      end_date: parse_end_date(r[:last_date]),
      suppressed: suppressed.map(&:iso8601).sort,
      planned: future.map { |d| { date: d.iso8601, suppressed: suppressed.include?(d) } }
    }
  end

  private

  def master_json(master)
    {
      id: master.id,
      date: master.date&.iso8601,
      amount: master.amount.to_f,
      note: master.note,
      direction: master.direction,
      type: master.type && { id: master.type.id, name: master.type.name },
      from_account: master.from_account && { id: master.from_account.id, name: master.from_account.name },
      to_account: master.to_account && { id: master.to_account.id, name: master.to_account.name },
      user: master.user && { id: master.user.id, name: master.user.name }
    }
  end

  def parse_end_date(raw)
    Date.parse(raw.to_s).iso8601 if raw.present?
  rescue ArgumentError, TypeError
    nil
  end
end
