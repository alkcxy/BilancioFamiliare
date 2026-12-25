module Repeatable
  extend ActiveSupport::Concern

  MAX_OCCURRENCES = 2000
  REPEAT_TYPES = [1, 2, 3].freeze # 1 days, 2 weeks, 3 months

  included do
    attr_accessor :repeat, :interval_repeat, :type_repeat, :week_repeat, :wday_repeat, :last_date_repeat, :day_of_month_repeat
    attr_accessor :planned, :recurrence_master_id, :recurrence_rule_id, :suppressed_dates

    has_one :recurrence_rule, foreign_key: :operation_id, dependent: :destroy

    after_save :sync_recurrence_rule

    def self.set_start_date(s_date = nil)
      @s_date = s_date
      def self.s_date
        @s_date
      end
    end

    def start_date
      (self.class.s_date && method(self.class.s_date).call) || super
    end

    def start_date=(start_date)
      (self.class.s_date && method("#{self.class.s_date}=").call(start_date)) || super
    end
  end

  def planned?
    !!@planned
  end

  # Virtual occurrences of this master up to horizon (inclusive). A missing
  # rule, an inactive rule or an invalid interval yield no occurrences; a
  # missing/invalid last_date means "repeat until the horizon". Dates listed
  # in the rule's suppressed array are skipped unless include_suppressed.
  def occurrence_dates(horizon, include_suppressed: false)
    rule = recurrence_rule
    return [] unless rule&.active?

    Repeatable.occurrence_dates(rule.rule, start_date, horizon, include_suppressed: include_suppressed)
  end

  def planned_occurrence?(date)
    return false if date.nil?

    rule = recurrence_rule
    rule&.active? && occurrence_dates(date).include?(date)
  end

  # Parses a list of date strings (e.g. the rule's suppressed array) into a
  # Set of Date, skipping unparseable entries.
  def self.parse_date_list(list)
    Array(list).filter_map do |d|
      Date.parse(d.to_s)
    rescue StandardError
      nil
    end.to_set
  end

  def self.align_to_wday(d, wday)
    d += 1.day while d.wday != wday
    d
  end

  def self.occurrence_dates(rule, start_date, horizon, include_suppressed: false)
    return [] if rule.blank? || start_date.blank? || horizon.blank?

    r = rule.with_indifferent_access
    interval = r[:interval].to_i
    return [] if interval < 1 || !REPEAT_TYPES.include?(r[:type].to_i)

    last_date = InputParsing.parse_date_strict(r[:last_date])
    suppressed = parse_date_list(r[:suppressed])
    dates = []
    i = 1
    while i <= MAX_OCCURRENCES
      d = occurrence_date_at(r, start_date, i)
      break if d.nil?
      break if last_date && d > last_date
      break if d > horizon

      dates << d if include_suppressed || !suppressed.include?(d)
      i += 1
    end
    dates
  end

  def self.occurrence_date_at(r, start_date, i)
    interval = r[:interval].to_i
    case r[:type].to_i
    when 1
      start_date + (interval * i).days
    when 2
      return nil if r[:wday].blank?

      align_to_wday(start_date + (interval * i).weeks, r[:wday].to_i)
    when 3
      d = (start_date + (interval * i).months).beginning_of_month
      if r[:day_of_month].present?
        target = [r[:day_of_month].to_i, d.end_of_month.day].min
        d + (target - 1).days
      else
        return nil if r[:wday].blank? || r[:week].blank?

        d = align_to_wday(d, r[:wday].to_i)
        month = d.month
        d += (r[:week].to_i - 1).weeks
        d -= 1.week if d.month != month
        d
      end
    end
  end

  private

  # The rule is persisted only when the form sends repeat params, so plain
  # saves/touches of an operation never deactivate an existing rule.
  def sync_recurrence_rule
    return if repeat.nil?

    if repeat.to_i == 1
      rule = {
        "interval" => interval_repeat.to_i,
        "type" => type_repeat.to_i,
        "week" => week_repeat.presence&.to_i,
        "wday" => wday_repeat.presence&.to_i,
        "day_of_month" => day_of_month_repeat.presence&.to_i,
        "last_date" => last_date_repeat.presence
      }
      if recurrence_rule
        # merge over the stored rule: server-managed keys (e.g. suppressed) survive a re-save
        recurrence_rule.update!(rule: recurrence_rule.rule.merge(rule), active: true)
      else
        rule["suppressed"] = normalized_suppressed_dates if suppressed_dates.present?
        create_recurrence_rule!(rule: rule, active: true)
      end
      # occurrences whose date has already passed become real immediately
      self.class.materialize_due!
    elsif recurrence_rule&.active?
      # the master is being saved here, so its cache fragments already invalidate
      recurrence_rule.deactivate!(touch_master: false)
    end
  end

  def normalized_suppressed_dates
    Array(suppressed_dates).filter_map do |d|
      Date.parse(d.to_s).to_s
    rescue ArgumentError, TypeError
      nil
    end.uniq
  end
end
