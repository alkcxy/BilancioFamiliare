require "test_helper"

# Direction rules and limit machinery of MovementStatistics. The parity with
# the legacy Operation implementations was verified during the cutover (see
# docs/piano-229.md); these tests pin the decided behavior.
class MovementStatisticsTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @bank = Account.create!(user: @user, name: "Banca Stat", kind: "bank",
                            opening_date: Date.new(2020, 1, 1), opening_balance: 100_000)
    @cash = Account.create!(user: @user, name: "Contanti Stat", kind: "cash",
                            opening_date: Date.new(2020, 1, 1), opening_balance: 100_000)
    @invest = Account.create!(user: @user, name: "Broker Stat", kind: "investment",
                              opening_date: Date.new(2020, 1, 1), opening_balance: 100_000)
    @food = Type.create!(name: "Cibo Stat")
    @fun = Type.create!(name: "Svago Stat")
    @income = Type.create!(name: "Entrate Stat")
  end

  def mov(date, amount, from:, to:, type: nil)
    Movement.create!(user_id: @user.id, date: date, amount: amount,
                     from_account_id: from&.id, to_account_id: to&.id, type_id: type&.id)
  end

  # --- direction rules ---

  test "internal bank to cash movement has zero signed amount" do
    m = mov(Date.new(2026, 3, 5), 100, from: @bank, to: @cash, type: @food)
    assert_equal 0.0, Movement.signed_amount(m)
  end

  test "transfer to investment account counts as cost on its type" do
    mov(Date.new(2026, 3, 5), 200, from: @bank, to: @invest, type: @food)
    ids = Movement.spending_type_ids
    assert_includes ids, @food.id
    assert_equal 200.0, Movement.net_spending(Movement.by_month(2026, 3), ids)
  end

  test "transfer from investment account is a storno" do
    mov(Date.new(2026, 3, 5), 200, from: @bank, to: @invest, type: @food)
    mov(Date.new(2026, 3, 6), 50, from: @invest, to: @bank, type: @food)
    ids = Movement.spending_type_ids
    assert_equal 150.0, Movement.net_spending(Movement.by_month(2026, 3), ids)
  end

  test "movement with nil to side and a category counts as cost" do
    mov(Date.new(2026, 3, 5), 80, from: @bank, to: nil, type: @fun)
    ids = Movement.spending_type_ids
    assert_equal 80.0, Movement.net_spending(Movement.by_month(2026, 3), ids)
  end

  test "movement with nil from side counts as income, not spending" do
    mov(Date.new(2026, 3, 5), 1000, from: nil, to: @bank, type: @income)
    assert_not_includes Movement.spending_type_ids, @income.id
    assert_equal(-1000.0, Movement.signed_amount(Movement.by_month(2026, 3).first))
  end

  test "disinvested movements never count as income" do
    rent = Type.create!(name: "Rientro Stat")
    mov(Date.new(2026, 3, 5), 200, from: @invest, to: @bank, type: rent)
    mov(Date.new(2026, 3, 6), 1000, from: nil, to: @bank, type: @income)
    ids = Movement.spending_type_ids
    assert_not_includes ids, rent.id
    # only the real income counts: the disinvested flow subtracts from the
    # invested counter and returns to the spendable balance, it is not income
    assert_equal 1000.0, Movement.income_sum(Movement.by_month(2026, 3), ids)
  end

  test "adjustment without category is excluded from spending stats" do
    mov(Date.new(2026, 3, 5), 5, from: @bank, to: nil)
    assert_equal 0.0, Movement.net_spending(Movement.by_month(2026, 3), Movement.spending_type_ids)
    assert_equal([], Movement.spending_by_type(Movement.by_month(2026, 3), Movement.spending_type_ids))
  end

  test "orphan movement keeps legacy sign semantics" do
    debit = Movement.create!(user_id: @user.id, date: Date.new(2026, 3, 5), amount: 70,
                             type_id: @food.id, sign: "-")
    credit = Movement.create!(user_id: @user.id, date: Date.new(2026, 3, 6), amount: 20,
                              type_id: @food.id, sign: "+")
    assert_equal 70.0, Movement.signed_amount(debit)
    assert_equal(-20.0, Movement.signed_amount(credit))
    assert_includes Movement.spending_type_ids, @food.id
  end

  test "orphan credit alone does not make the type a spending category" do
    Movement.create!(user_id: @user.id, date: Date.new(2026, 3, 5), amount: 70,
                     type_id: @income.id, sign: "+")
    assert_not_includes Movement.spending_type_ids, @income.id
  end

  test "refunds on a spending category reduce its net spending" do
    mov(Date.new(2026, 3, 5), 100, from: @bank, to: nil, type: @food)
    mov(Date.new(2026, 3, 6), 30, from: nil, to: @bank, type: @food)
    ids = Movement.spending_type_ids
    assert_equal 70.0, Movement.net_spending(Movement.by_month(2026, 3), ids)
  end

  # --- limits ---

  test "effective_monthly_limit picks latest entry up to the month" do
    type = Type.create!(name: "Limiti Stat", spending_limit: [
                          { "year" => 2026, "month" => 1, "amount" => 400 },
                          { "year" => 2026, "month" => 6, "amount" => 500 }
                        ])
    assert_equal 400.0, Movement.effective_monthly_limit(type, 2026, 3)
    assert_equal 500.0, Movement.effective_monthly_limit(type, 2026, 7)
    assert_equal 500.0, Movement.effective_monthly_limit(type, 2027, 1)
  end

  test "effective_monthly_limit falls back to spending_roof" do
    type = Type.create!(name: "Roof Stat", spending_roof: 250)
    assert_equal 250.0, Movement.effective_monthly_limit(type, 2026, 3)
  end

  test "yearly_limit sums the twelve effective monthly limits" do
    type = Type.create!(name: "Limiti2 Stat", spending_limit: [
                          { "year" => 2026, "month" => 1, "amount" => 100 }
                        ])
    assert_equal 1200.0, Movement.yearly_limit(type, 2026)
  end

  test "SQL and Ruby signed amount agree on every direction" do
    invest = @invest
    invest2 = Account.create!(user: @user, name: "Broker Due Stat", kind: "investment",
                              opening_date: Date.new(2020, 1, 1), opening_balance: 100_000)
    rows = [
      mov(Date.new(2026, 3, 1), 10, from: @bank, to: @cash, type: @food),      # internal: 0
      mov(Date.new(2026, 3, 2), 10, from: @bank, to: invest, type: @food),     # to investment: +
      mov(Date.new(2026, 3, 3), 10, from: invest, to: @bank, type: @food),     # from investment: -
      mov(Date.new(2026, 3, 4), 10, from: @bank, to: nil, type: @food),        # to null: +
      mov(Date.new(2026, 3, 5), 10, from: nil, to: @bank, type: @food), # from null: -
      Movement.create!(user_id: @user.id, date: Date.new(2026, 3, 6), amount: 10, type_id: @food.id, sign: "-"), # orphan debit: +
      Movement.create!(user_id: @user.id, date: Date.new(2026, 3, 7), amount: 10, type_id: @food.id, sign: "+"), # orphan credit: -
      mov(Date.new(2026, 3, 8), 10, from: @bank, to: nil), # adjustment: + (no category)
      mov(Date.new(2026, 3, 9), 10, from: invest, to: nil, type: @food), # investment to null: + (cost)
      mov(Date.new(2026, 3, 10), 10, from: nil, to: invest, type: @food), # null to investment: - (income)
      mov(Date.new(2026, 3, 11), 10, from: invest, to: invest2, type: @food) # investment to investment: 0
    ]
    sql_rows = Movement.where(id: rows.map(&:id)).joins(Movement::DIRECTION_JOINS)
                       .pluck(:id, Arel.sql(Movement::SIGNED_AMOUNT_SQL))
    assert_equal rows.size, sql_rows.size
    sql_rows.each do |id, sql_signed|
      assert_equal Movement.signed_amount(Movement.find(id)), sql_signed.to_f, "direction mismatch for movement #{id}"
    end
  end
end
