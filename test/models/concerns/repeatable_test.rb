require "test_helper"

class RepeatableTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @type = types(:one)
    @account = accounts(:one)
  end

  def create_master(**opts)
    attrs = {
      amount: 100, date: Date.new(2026, 1, 15), sign: "-", user: @user, account: @account, type: @type,
      repeat: "1", interval_repeat: "1", type_repeat: "3",
      day_of_month_repeat: "15", last_date_repeat: "2026-07-15"
    }.merge(opts)
    # create at the master date so no occurrence is due yet (auto-materialization)
    travel_to(attrs[:date]) { Operation.create!(attrs) }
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
    assert rule, "expected a persisted recurrence rule"
    assert rule.active?
    assert_equal 1, rule.rule["interval"]
    assert_equal 3, rule.rule["type"]
    assert_equal 15, rule.rule["day_of_month"]
    assert_equal "2026-07-15", rule.rule["last_date"]
  end

  test "repeat=0 on update deactivates the rule without deleting it" do
    op = create_master
    op.update!(repeat: "0")
    assert op.reload.recurrence_rule
    assert_not op.recurrence_rule.active?
  end

  test "saving without repeat params leaves the rule untouched" do
    op = create_master
    op.update!(note: "changed")
    assert op.reload.recurrence_rule.active?
  end

  test "destroying the master removes the rule" do
    op = create_master
    op.destroy
    assert_nil RecurrenceRule.find_by(operation_id: op.id)
  end

  test "destroying the master never deletes realized operations, only unlinks them" do
    op = create_master
    travel_to Date.new(2026, 3, 20) do
      Operation.materialize_due!
      child_ids = Operation.where(source_operation_id: op.id).pluck(:id)
      assert_equal 2, child_ids.size
      op.destroy
      survivors = Operation.where(id: child_ids)
      assert_equal child_ids.size, survivors.count
      assert(survivors.all? { |c| c.source_operation_id.nil? })
    end
  end

  test "occurrence dates for monthly day_of_month stop at last_date" do
    op = create_master
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal (1..6).map { |i| Date.new(2026, 1 + i, 15) }, dates
  end

  test "occurrence dates clamp to end of month when day does not exist" do
    op = create_master(date: Date.new(2026, 1, 31), day_of_month_repeat: "31", last_date_repeat: "2026-03-31")
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 2, 28), Date.new(2026, 3, 31)], dates
  end

  test "occurrence dates for weekday-based monthly repeat" do
    # 2026-01-05 is a Monday (wday=1)
    op = create_master(date: Date.new(2026, 1, 5), day_of_month_repeat: nil, week_repeat: "1", wday_repeat: "1", last_date_repeat: "2026-03-31")
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 2, 2), Date.new(2026, 3, 2)], dates
    dates.each { |d| assert_equal 1, d.wday }
  end

  test "occurrence dates for weekly repeat land on the chosen weekday" do
    # 2026-01-05 is a Monday; occurrences shift forward to Wednesday (wday=3)
    op = create_master(date: Date.new(2026, 1, 5), type_repeat: "2", day_of_month_repeat: nil, wday_repeat: "3", last_date_repeat: "2026-02-01")
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 1, 14), Date.new(2026, 1, 21), Date.new(2026, 1, 28)], dates
  end

  test "occurrence dates for daily repeat" do
    op = create_master(type_repeat: "1", interval_repeat: "2", day_of_month_repeat: nil, last_date_repeat: "2026-01-20")
    dates = op.occurrence_dates(Date.new(2026, 12, 31))
    assert_equal [Date.new(2026, 1, 17), Date.new(2026, 1, 19)], dates
  end

  test "rule without last_date projects up to the horizon" do
    op = create_master(last_date_repeat: nil)
    dates = op.occurrence_dates(Date.new(2026, 4, 30))
    assert_equal [Date.new(2026, 2, 15), Date.new(2026, 3, 15), Date.new(2026, 4, 15)], dates
  end

  test "invalid interval yields no occurrences" do
    op = create_master(interval_repeat: "0")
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

  test "planned_occurrences skips dates already realized as real operations" do
    op = create_master
    Operation.create!(amount: op.amount, date: Date.new(2026, 3, 15), sign: "-", user: @user, account: @account, type: @type, source_operation_id: op.id)
    planned = Operation.planned_occurrences(from_date: Date.new(2026, 1, 1), to_date: Date.new(2026, 12, 31))
    assert_not_includes planned.map(&:date), Date.new(2026, 3, 15)
    assert_includes planned.map(&:date), Date.new(2026, 4, 15)
  end

  test "materialize_due! turns past occurrences of active rules into real operations, idempotently" do
    op = create_master
    travel_to Date.new(2026, 4, 20) do
      created = Operation.materialize_due!
      assert_equal 3, created.size
      realized = Operation.where(source_operation_id: op.id).order(:date)
      assert_equal [Date.new(2026, 2, 15), Date.new(2026, 3, 15), Date.new(2026, 4, 15)], realized.map(&:date)
      # future occurrences stay planned
      planned = Operation.planned_occurrences(from_date: Date.new(2026, 4, 20), to_date: Date.new(2026, 12, 31))
      assert_equal [Date.new(2026, 5, 15), Date.new(2026, 6, 15), Date.new(2026, 7, 15)], planned.map(&:date)
      # idempotent
      assert_empty Operation.materialize_due!
      assert_equal 3, Operation.where(source_operation_id: op.id).count
    end
  end

  test "materialize_due! skips rules that were deactivated before the date passed" do
    op = create_master
    op.recurrence_rule.update!(active: false)
    travel_to Date.new(2026, 6, 1) do
      assert_empty Operation.materialize_due!
      assert_empty Operation.where(source_operation_id: op.id)
    end
  end

  test "editing the rule never touches realized operations, only the future projection" do
    op = create_master
    travel_to Date.new(2026, 3, 20) do
      Operation.materialize_due!
      assert_equal [Date.new(2026, 2, 15), Date.new(2026, 3, 15)], Operation.where(source_operation_id: op.id).order(:date).map(&:date)
      op.update!(repeat: "1", interval_repeat: "1", type_repeat: "3", day_of_month_repeat: "10", last_date_repeat: nil)
      realized = Operation.where(source_operation_id: op.id).order(:date).map(&:date)
      assert_includes realized, Date.new(2026, 2, 15)
      assert_includes realized, Date.new(2026, 3, 15)
      planned = Operation.planned_occurrences(from_date: Date.new(2026, 3, 20), to_date: Date.new(2026, 6, 30))
      assert_equal [Date.new(2026, 4, 10), Date.new(2026, 5, 10), Date.new(2026, 6, 10)], planned.map(&:date)
    end
  end

  test "suppressed dates are skipped by occurrence_dates, planned_occurrences and materialize_due!" do
    op = create_master
    op.recurrence_rule.update!(rule: op.recurrence_rule.rule.merge("suppressed" => ["2026-03-15"]))
    assert_not_includes op.reload.occurrence_dates(Date.new(2026, 12, 31)), Date.new(2026, 3, 15)
    assert_includes op.occurrence_dates(Date.new(2026, 12, 31), include_suppressed: true), Date.new(2026, 3, 15)
    planned = Operation.planned_occurrences(from_date: Date.new(2026, 1, 1), to_date: Date.new(2026, 12, 31))
    assert_not_includes planned.map(&:date), Date.new(2026, 3, 15)
    travel_to Date.new(2026, 4, 20) do
      Operation.materialize_due!
      realized = Operation.where(source_operation_id: op.id).map(&:date)
      assert_not_includes realized, Date.new(2026, 3, 15)
      assert_includes realized, Date.new(2026, 2, 15)
    end
  end

  test "re-saving the master with the same rule keeps the suppressed dates" do
    op = create_master
    op.recurrence_rule.update!(rule: op.recurrence_rule.rule.merge("suppressed" => ["2026-03-15"]))
    travel_to Date.new(2026, 1, 15) do
      op.update!(repeat: "1", interval_repeat: "1", type_repeat: "3", day_of_month_repeat: "15", last_date_repeat: "2026-07-15")
    end
    assert_includes op.reload.recurrence_rule.rule["suppressed"], "2026-03-15"
    planned = Operation.planned_occurrences(from_date: Date.new(2026, 1, 1), to_date: Date.new(2026, 12, 31))
    assert_not_includes planned.map(&:date), Date.new(2026, 3, 15)
    assert_includes planned.map(&:date), Date.new(2026, 4, 15)
  end

  test "deactivating the rule keeps realized operations as real history" do
    op = create_master
    travel_to Date.new(2026, 3, 20) do
      Operation.materialize_due!
      op.update!(repeat: "0")
      assert_not op.reload.recurrence_rule.active?
      assert_equal 2, Operation.where(source_operation_id: op.id).count
      assert_empty Operation.planned_occurrences(from_date: Date.new(2026, 1, 1), to_date: Date.new(2026, 12, 31))
    end
  end

  test "create with suppressed_dates persists them in the rule and skips those occurrences" do
    op = create_master(suppressed_dates: %w[2026-03-15 2026-05-15])
    assert_equal %w[2026-03-15 2026-05-15], op.reload.recurrence_rule.rule["suppressed"]
    dates = op.occurrence_dates(Date.new(2026, 12, 31)).map(&:to_s)
    assert_equal %w[2026-02-15 2026-04-15 2026-06-15 2026-07-15], dates
  end

  test "create with suppressed_dates ignores unparseable dates" do
    op = create_master(suppressed_dates: ["not-a-date", "2026-03-15"])
    assert_equal %w[2026-03-15], op.reload.recurrence_rule.rule["suppressed"]
  end

  test "update without suppressed_dates keeps the server-managed suppressed dates" do
    op = create_master
    op.recurrence_rule.update!(rule: op.recurrence_rule.rule.merge("suppressed" => %w[2026-03-15]))
    op.update!(repeat: "1", interval_repeat: "2", type_repeat: "3", day_of_month_repeat: "15", last_date_repeat: "2026-07-15")
    assert_equal %w[2026-03-15], op.reload.recurrence_rule.rule["suppressed"]
  end
end
