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
    Movement.build_occurrence(@master, Date.new(2026, 2, 1)).save!
    json = rule.facade_json(today: Date.new(2026, 1, 15))
    assert_equal "2026-03-01", json[:next_occurrence]
    assert_not_includes json[:planned].map { |p| p[:date] }, "2026-02-01"
  end
end
