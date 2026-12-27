require "test_helper"

class MovementRecurrenceTest < ActiveSupport::TestCase
  setup do
    Movement.delete_all
    RecurrenceRule.delete_all
    @user = users(:one)
    @type = types(:one)
    @account = accounts(:one)
    @other = accounts(:two)
    @investment = Account.create!(name: "Conto investimento test", kind: "investment",
                                  opening_balance: 0, opening_date: Date.new(2015, 1, 1))
  end

  def create_master(**attrs)
    attrs = {
      amount: 100, date: Date.new(2026, 1, 15), user: @user, type: @type,
      from_account: nil, to_account: @account,
      repeat: "1", interval_repeat: "1", type_repeat: "3",
      day_of_month_repeat: "15", last_date_repeat: "2026-07-15"
    }.merge(attrs)
    # create at the master date so no occurrence is due yet
    travel_to(attrs[:date]) { Movement.create!(attrs) }
  end

  test "repeat params persist a rule pointing at the movement id" do
    m = create_master
    rule = m.reload.recurrence_rule
    assert rule.present?
    assert_equal m.id, rule.operation_id
    assert_equal m, rule.movement
    assert rule.active?
  end

  test "occurrence_dates skips suppressed dates" do
    m = create_master(suppressed_dates: %w[2026-03-15])
    dates = m.occurrence_dates(Date.new(2026, 12, 31)).map(&:to_s)
    assert_not_includes dates, "2026-03-15"
    assert_includes dates, "2026-02-15"
  end

  test "occurrence_dates returns no dates for a monthly week rule without wday" do
    rule = { "interval" => 1, "type" => 3, "week" => 2, "wday" => nil }
    dates = Repeatable.occurrence_dates(rule, Date.new(2026, 1, 15), Date.new(2026, 12, 31))
    assert_equal [], dates
  end

  test "occurrence_dates returns no dates for a monthly week rule without week" do
    rule = { "interval" => 1, "type" => 3, "week" => nil, "wday" => 1 }
    dates = Repeatable.occurrence_dates(rule, Date.new(2026, 1, 15), Date.new(2026, 12, 31))
    assert_equal [], dates
  end

  test "occurrence_dates returns no dates for a weekly rule without wday" do
    rule = { "interval" => 1, "type" => 2, "wday" => nil }
    dates = Repeatable.occurrence_dates(rule, Date.new(2026, 1, 15), Date.new(2026, 12, 31))
    assert_equal [], dates
  end

  test "materialize_due creates linked children and skips realized and suppressed" do
    m = create_master(suppressed_dates: %w[2026-03-15])
    travel_to Date.new(2026, 4, 20) do
      created = Movement.materialize_due!
      child_dates = created.map { |c| c.date.to_s }
      assert_equal %w[2026-02-15 2026-04-15], child_dates.sort
      assert(created.all? { |c| c.source_movement_id == m.id })
      # idempotent on a second call
      assert_empty Movement.materialize_due!
    end
  end

  test "materialize_due skips occurrences that fail validation" do
    create_master(from_account: @account, to_account: nil, amount: 10)
    # drain the account to zero so every outgoing child fails the balance validation
    Movement.create!(amount: 99_990, date: Date.new(2026, 1, 15), user: @user,
                     from_account: @account, to_account: @other)
    travel_to Date.new(2026, 4, 20) do
      assert_empty Movement.materialize_due!
    end
  end

  test "planned_occurrences returns virtual dups and skips realized ones" do
    m = create_master
    travel_to Date.new(2026, 2, 20) do
      Movement.materialize_due!
    end
    planned = Movement.planned_occurrences(from_date: Date.new(2026, 1, 1), to_date: Date.new(2026, 12, 31))
    dates = planned.map { |o| o.date.to_s }
    assert_not_includes dates, "2026-02-15"
    assert_includes dates, "2026-03-15"
    assert planned.all?(&:planned?)
    assert(planned.all? { |o| o.recurrence_master_id == m.id })
    assert(planned.all? { |o| o.id.nil? })
  end

  test "destroying the master nullifies the children source" do
    m = create_master
    travel_to(Date.new(2026, 3, 20)) { Movement.materialize_due! }
    child = Movement.where.not(source_movement_id: nil).first
    assert child.present?
    m.destroy
    assert_nil child.reload.source_movement_id
  end

  test "signed_amount follows the direction decisions" do
    ext_out = Movement.new(amount: 10, from_account: @account, to_account: nil, type: @type, date: Date.current, user: @user)
    assert_equal 10.0, Movement.signed_amount(ext_out)
    assert_equal "cost", ext_out.direction

    ext_in = Movement.new(amount: 10, from_account: nil, to_account: @account, type: @type, date: Date.current, user: @user)
    assert_equal(-10.0, Movement.signed_amount(ext_in))
    assert_equal "income", ext_in.direction

    to_inv = Movement.new(amount: 10, from_account: @account, to_account: @investment, type: @type, date: Date.current, user: @user)
    assert_equal 10.0, Movement.signed_amount(to_inv)
    assert_equal "invested", to_inv.direction

    from_inv = Movement.new(amount: 10, from_account: @investment, to_account: @account, type: @type, date: Date.current, user: @user)
    assert_equal(-10.0, Movement.signed_amount(from_inv))
    assert_equal "disinvested", from_inv.direction

    inv_to_null = Movement.new(amount: 10, from_account: @investment, to_account: nil, type: @type, date: Date.current, user: @user)
    assert_equal 10.0, Movement.signed_amount(inv_to_null)
    assert_equal "cost", inv_to_null.direction

    null_to_inv = Movement.new(amount: 10, from_account: nil, to_account: @investment, type: @type, date: Date.current, user: @user)
    assert_equal(-10.0, Movement.signed_amount(null_to_inv))
    assert_equal "income", null_to_inv.direction

    internal = Movement.new(amount: 10, from_account: @account, to_account: @other, type: @type, date: Date.current, user: @user)
    assert_equal 0.0, Movement.signed_amount(internal)
    assert_equal "internal", internal.direction

    orphan_debit = Movement.new(amount: 10, from_account: nil, to_account: nil, type: @type, sign: "-", date: Date.current, user: @user)
    assert_equal 10.0, Movement.signed_amount(orphan_debit)

    orphan_credit = Movement.new(amount: 10, from_account: nil, to_account: nil, type: @type, sign: "+", date: Date.current, user: @user)
    assert_equal(-10.0, Movement.signed_amount(orphan_credit))
  end

  test "facade readers derive sign and account from the sides" do
    m = Movement.new(amount: 10, from_account: @account, to_account: nil, type: @type, date: Date.current, user: @user)
    assert_equal "-", m.sign
    assert_equal @account, m.account
    assert_equal @account.id, m.account_id

    inn = Movement.new(amount: 10, from_account: nil, to_account: @other, type: @type, date: Date.current, user: @user)
    assert_equal "+", inn.sign
    assert_equal @other, inn.account

    orphan = Movement.new(amount: 10, from_account: nil, to_account: nil, type: @type, sign: "+", date: Date.current, user: @user)
    assert_equal "+", orphan.sign
    assert_nil orphan.account
    assert orphan.orphan?
  end

  test "materialize_due applies the rule amount override only to new occurrences" do
    m = create_master
    m.recurrence_rule.update!(rule: m.recurrence_rule.rule.merge("amount" => 25))
    travel_to Date.new(2026, 3, 20) do
      created = Movement.materialize_due!
      assert_equal %w[2026-02-15 2026-03-15], created.map { |c| c.date.to_s }.sort
      assert(created.all? { |c| c.amount == 25 })
    end
    assert_equal 100, m.reload.amount, "the master keeps its own amount"
  end

  test "occurrences realized before the override keep their original amount" do
    m = create_master
    travel_to(Date.new(2026, 2, 20)) { Movement.materialize_due! }
    realized = Movement.find_by(source_movement_id: m.id, date: Date.new(2026, 2, 15))
    assert_equal 100, realized.amount

    m.recurrence_rule.update!(rule: m.recurrence_rule.rule.merge("amount" => 25))
    travel_to(Date.new(2026, 3, 20)) { Movement.materialize_due! }
    assert_equal 100, realized.reload.amount, "already realized occurrences are untouched"
    assert_equal 25, Movement.find_by(source_movement_id: m.id, date: Date.new(2026, 3, 15)).amount
  end

  test "planned_occurrences carry the rule amount override" do
    m = create_master
    m.recurrence_rule.update!(rule: m.recurrence_rule.rule.merge("amount" => 25))
    planned = Movement.planned_occurrences(from_date: Date.new(2026, 2, 1), to_date: Date.new(2026, 12, 31))
    assert planned.any?
    assert(planned.all? { |o| o.amount == 25 })
    assert(planned.all? { |o| o.recurrence_master_id == m.id })
  end

  test "planned_occurrences keep the master amount without an override" do
    create_master
    planned = Movement.planned_occurrences(from_date: Date.new(2026, 2, 1), to_date: Date.new(2026, 12, 31))
    assert planned.any?
    assert(planned.all? { |o| o.amount == 100 })
  end

  test "recurrence_group planned entries carry the effective amount" do
    m = create_master
    group = m.reload.recurrence_group(today: Date.new(2026, 2, 1))
    assert(group[:planned].any? { |p| p[:amount] == 100.0 })

    m.recurrence_rule.update!(rule: m.recurrence_rule.rule.merge("amount" => 25))
    group = m.reload.recurrence_group(today: Date.new(2026, 2, 1))
    assert group[:planned].any?
    assert(group[:planned].all? { |p| p[:amount] == 25.0 })
  end

  test "materialize_due ignores a stored override beyond the column limit" do
    m = create_master
    m.recurrence_rule.update!(rule: m.recurrence_rule.rule.merge("amount" => 100_000_000_000))
    travel_to Date.new(2026, 3, 20) do
      created = Movement.materialize_due!
      assert created.any?
      assert(created.all? { |c| c.amount == 100 }, "the out-of-range override is ignored, occurrences use the master amount")
    end
  end

  test "build_occurrence requires the resolved amount" do
    m = create_master
    assert_raises(ArgumentError) { Movement.build_occurrence(m, Date.new(2026, 2, 15)) }
  end
end
