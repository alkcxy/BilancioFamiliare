require 'test_helper'

class RepeatableTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @type = types(:one)
    @account = accounts(:one)
  end

  def create_master(**opts)
    Operation.create!({
      amount: 100, date: Date.new(2026, 1, 15), sign: '-', user: @user, account: @account, type: @type,
      repeat: '1', interval_repeat: '1', type_repeat: '3',
      day_of_month_repeat: '15', last_date_repeat: '2026-07-15'
    }.merge(opts))
  end

  test "repeat=1 persists a recurrence rule and creates no physical children nor broadcasts" do
    payloads = []
    before = Operation.count
    op = nil
    ActionCable.server.stub(:broadcast, ->(_stream, data) { payloads << data }) do
      op = create_master
    end

    assert_equal before + 1, Operation.count
    assert_empty payloads

    rule = op.recurrence_rule
    assert rule, 'expected a persisted recurrence rule'
    assert rule.active?
    assert_equal 1, rule.rule['interval']
    assert_equal 3, rule.rule['type']
    assert_equal 15, rule.rule['day_of_month']
    assert_equal '2026-07-15', rule.rule['last_date']
  end

  test "repeat=0 on update deactivates the rule without deleting it" do
    op = create_master
    op.update!(repeat: '0')
    assert op.reload.recurrence_rule
    assert_not op.recurrence_rule.active?
  end

  test "saving without repeat params leaves the rule untouched" do
    op = create_master
    op.update!(note: 'changed')
    assert op.reload.recurrence_rule.active?
  end

  test "destroying the master removes the rule" do
    op = create_master
    op.destroy
    assert_nil RecurrenceRule.find_by(operation_id: op.id)
  end

  test "occurrence dates for monthly day_of_month stop at last_date" do
    op = create_master
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal (1..6).map { |i| Date.new(2026, 1 + i, 15) }, dates
  end

  test "occurrence dates clamp to end of month when day does not exist" do
    op = create_master(date: Date.new(2026, 1, 31), day_of_month_repeat: '31', last_date_repeat: '2026-03-31')
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 2, 28), Date.new(2026, 3, 31)], dates
  end

  test "occurrence dates for weekday-based monthly repeat" do
    # 2026-01-05 is a Monday (wday=1)
    op = create_master(date: Date.new(2026, 1, 5), day_of_month_repeat: nil, week_repeat: '1', wday_repeat: '1', last_date_repeat: '2026-03-31')
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 2, 2), Date.new(2026, 3, 2)], dates
    dates.each { |d| assert_equal 1, d.wday }
  end

  test "occurrence dates for weekly repeat land on the chosen weekday" do
    # 2026-01-05 is a Monday; occurrences shift forward to Wednesday (wday=3)
    op = create_master(date: Date.new(2026, 1, 5), type_repeat: '2', day_of_month_repeat: nil, wday_repeat: '3', last_date_repeat: '2026-02-01')
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 1, 14), Date.new(2026, 1, 21), Date.new(2026, 1, 28)], dates
  end

  test "occurrence dates for daily repeat" do
    op = create_master(type_repeat: '1', interval_repeat: '2', day_of_month_repeat: nil, last_date_repeat: '2026-01-20')
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 1, 17), Date.new(2026, 1, 19)], dates
  end

  test "rule without last_date projects up to the horizon" do
    op = create_master(last_date_repeat: nil)
    dates = op.occurrence_dates(Date.new(2026, 4, 30))
    assert_equal [Date.new(2026, 2, 15), Date.new(2026, 3, 15), Date.new(2026, 4, 15)], dates
  end

  test "invalid interval yields no occurrences" do
    op = create_master(interval_repeat: '0')
    assert_empty op.occurrence_dates(Date.new(2026, 12, 31))
  end

  test "inactive rule yields no occurrences" do
    op = create_master
    op.recurrence_rule.update!(active: false)
    assert_empty op.reload.occurrence_dates(Date.new(2026, 12, 31))
  end

  test "planned_occurrences returns unsaved occurrences flagged planned with the master id" do
    op = create_master
    planned = Operation.planned_occurrences(from_date: Date.new(2026, 3, 1), to_date: Date.new(2026, 4, 30))
    assert_equal [Date.new(2026, 3, 15), Date.new(2026, 4, 15)], planned.map(&:date).sort
    p = planned.first
    assert_not p.persisted?
    assert p.planned?
    assert_equal op.id, p.recurrence_master_id
    assert_equal op.amount, p.amount
    assert_equal op.type_id, p.type_id
  end

  test "planned_occurrences skips inactive rules" do
    op = create_master
    op.recurrence_rule.update!(active: false)
    assert_empty Operation.planned_occurrences(from_date: Date.new(2026, 1, 1), to_date: Date.new(2026, 12, 31))
  end
end
