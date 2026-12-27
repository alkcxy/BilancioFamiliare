require "test_helper"

class RecurrenceRuleTest < ActiveSupport::TestCase
  setup do
    Movement.delete_all
    RecurrenceRule.delete_all
    @user = users(:one)
    @master = Movement.create!(from_account: accounts(:one), to_account: nil, type: types(:one), user: @user, amount: 100, date: Date.new(2026, 1, 1))
  end

  def build_rule(attrs)
    @master.recurrence_rule&.destroy
    @master.create_recurrence_rule!(rule: attrs, active: true)
  end

  test "summary for a daily rule" do
    assert_equal "ogni giorno", build_rule("interval" => 1, "type" => 1).summary
    assert_equal "ogni 3 giorni", build_rule("interval" => 3, "type" => 1).summary
  end

  test "summary for a weekly rule names the weekday" do
    assert_equal "ogni settimana il lunedì", build_rule("interval" => 1, "type" => 2, "wday" => 1).summary
    assert_equal "ogni 2 settimane il venerdì", build_rule("interval" => 2, "type" => 2, "wday" => 5).summary
    assert_equal "ogni settimana la domenica", build_rule("interval" => 1, "type" => 2, "wday" => 0).summary
  end

  test "summary for a monthly rule with day_of_month" do
    assert_equal "ogni mese il giorno 15", build_rule("interval" => 1, "type" => 3, "day_of_month" => 15).summary
    assert_equal "ogni 3 mesi il giorno 1", build_rule("interval" => 3, "type" => 3, "day_of_month" => 1).summary
  end

  test "summary for a monthly rule with week and wday uses the ordinal" do
    assert_equal "ogni mese il primo lunedì", build_rule("interval" => 1, "type" => 3, "week" => 1, "wday" => 1).summary
    assert_equal "ogni 2 mesi il quarto venerdì", build_rule("interval" => 2, "type" => 3, "week" => 4, "wday" => 5).summary
    assert_equal "ogni mese l'ultimo sabato", build_rule("interval" => 1, "type" => 3, "week" => 5, "wday" => 6).summary
  end

  test "summary is nil for an invalid rule" do
    assert_nil build_rule("interval" => 0, "type" => 1).summary
    assert_nil build_rule("interval" => 1, "type" => 9).summary
    assert_nil build_rule("interval" => 1, "type" => 2, "wday" => nil).summary
    assert_nil build_rule("interval" => 1, "type" => 2, "wday" => 7).summary
    assert_nil build_rule("interval" => 1, "type" => 3, "week" => 6, "wday" => 1).summary
  end

  test "facade_json yields no occurrences for inactive rules and orphaned masters" do
    rule = build_rule("interval" => 1, "type" => 1)
    rule.update!(active: false)
    json = rule.facade_json
    assert_nil json[:next_occurrence]
    assert_empty json[:planned]

    rule.update!(active: true)
    @master.delete
    json = rule.reload.facade_json
    assert_nil json[:master]
    assert_nil json[:kind]
    assert_nil json[:next_occurrence]
    assert_empty json[:planned]
  end

  test "facade_json end_date is nil for an unparseable last_date" do
    rule = build_rule("interval" => 1, "type" => 1, "last_date" => "abc")
    assert_nil rule.facade_json[:end_date]
  end

  test "facade_json excludes occurrences already realized as real movements" do
    rule = build_rule("interval" => 1, "type" => 3, "day_of_month" => 1)
    Movement.build_occurrence(@master, Date.new(2026, 2, 1), amount: rule.effective_amount).save!
    json = rule.facade_json(today: Date.new(2026, 1, 15))
    assert_equal "2026-03-01", json[:next_occurrence]
    assert_not_includes json[:planned].map { |p| p[:date] }, "2026-02-01"
  end

  test "effective_amount falls back to the master amount without an override" do
    rule = build_rule("interval" => 1, "type" => 1)
    assert_equal 100, rule.effective_amount
    assert_nil rule.facade_json[:amount_override]
    assert_equal 100.0, rule.facade_json[:effective_amount]
  end

  test "effective_amount uses a positive rule override" do
    rule = build_rule("interval" => 1, "type" => 1, "amount" => 12.5)
    assert_equal 12.5, rule.effective_amount
    json = rule.facade_json
    assert_equal 12.5, json[:amount_override]
    assert_equal 12.5, json[:effective_amount]
    assert_equal 100.0, json[:master]["amount"].to_f, "the master amount is untouched"
  end

  test "effective_amount ignores overrides that are not positive numbers" do
    rule = build_rule("interval" => 1, "type" => 1, "amount" => -5)
    assert_equal 100, rule.effective_amount
    rule.update!(rule: rule.rule.merge("amount" => "abc"))
    assert_equal 100, rule.effective_amount
    rule.update!(rule: rule.rule.merge("amount" => nil))
    assert_equal 100, rule.effective_amount
    assert_nil rule.facade_json[:amount_override]
  end

  test "parse_amount_override checks format, positivity and the column limit" do
    assert_nil RecurrenceRule.parse_amount_override(nil)
    assert_nil RecurrenceRule.parse_amount_override("")
    assert_nil RecurrenceRule.parse_amount_override("abc")
    assert_nil RecurrenceRule.parse_amount_override("-5")
    assert_nil RecurrenceRule.parse_amount_override("0")
    assert_nil RecurrenceRule.parse_amount_override("1e999"), "beyond the decimal(12,2) column limit"
    assert_nil RecurrenceRule.parse_amount_override("10000000000000")
    assert_nil RecurrenceRule.parse_amount_override("9999999999.991")
    assert_equal BigDecimal("12.5"), RecurrenceRule.parse_amount_override("12.5")
    assert_equal BigDecimal("9999999999.99"), RecurrenceRule.parse_amount_override("9999999999.99")
    assert_equal BigDecimal("12.5"), RecurrenceRule.parse_amount_override(12.5)
  end

  test "amount_override ignores a stored value beyond the column limit" do
    rule = build_rule("interval" => 1, "type" => 1, "amount" => 100_000_000_000)
    assert_nil rule.amount_override
    assert_equal 100, rule.effective_amount
    assert_nil rule.facade_json[:amount_override]
    assert_equal 100.0, rule.facade_json[:effective_amount]
  end
end
