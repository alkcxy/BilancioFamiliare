require "test_helper"

# MovementStatistics must reproduce the legacy Operation statistics on the
# copied data (parity) and apply the decided direction rules.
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

  def op(date, amount, sign, type: @food, account: @bank)
    o = Operation.new(user_id: @user.id, date: date, amount: amount, sign: sign,
                      type_id: type.id, account_id: account&.id)
    # orphan operations predate the account-required validation
    account.nil? ? o.save!(validate: false) : o.save!
    o
  end

  def mov(date, amount, from:, to:, type: nil)
    Movement.create!(user_id: @user.id, date: date, amount: amount,
                     from_account_id: from&.id, to_account_id: to&.id, type_id: type&.id)
  end

  def copy!
    Movement.delete_all
    LegacyMovementCopy.copy_all
  end

  # --- parity with legacy statistics on the same logical data ---

  test "spending_type_ids matches legacy" do
    op(Date.new(2026, 3, 5), 100, "-")
    op(Date.new(2026, 3, 6), 30, "+", type: @food) # refund: food stays spending
    op(Date.new(2026, 3, 7), 50, "+", type: @income) # pure income type
    op(Date.new(2026, 3, 8), 70, "-", type: @fun, account: nil) # orphan debit

    copy!

    assert_equal Operation.spending_type_ids.sort, Movement.spending_type_ids.sort
  end

  test "net_spending matches legacy Operation.net_spending" do
    op(Date.new(2026, 3, 5), 100, "-")
    op(Date.new(2026, 3, 6), 30, "+", type: @food) # refund reduces spending
    op(Date.new(2026, 3, 7), 50, "-", type: @fun)
    op(Date.new(2026, 3, 8), 900, "+", type: @income) # income: not spending

    copy!

    ids = Operation.spending_type_ids
    assert_equal Operation.net_spending(Operation.by_month(2026, 3), ids),
                 Movement.net_spending(Movement.by_month(2026, 3), ids)
  end

  test "spending_by_type matches legacy" do
    op(Date.new(2026, 3, 5), 100, "-")
    op(Date.new(2026, 3, 6), 40, "-", type: @fun)
    op(Date.new(2026, 3, 7), 25, "+", type: @food) # refund

    copy!

    ids = Operation.spending_type_ids
    assert_equal Operation.spending_by_type(Operation.by_month(2026, 3), ids),
                 Movement.spending_by_type(Movement.by_month(2026, 3), ids)
  end

  test "period_savings matches legacy on copied data" do
    @food.update!(spending_limit: [{ "year" => 2026, "month" => 1, "amount" => 400 }])
    op(Date.new(2026, 3, 5), 100, "-")
    op(Date.new(2026, 3, 6), 300, "+", type: @income)

    copy!

    assert_equal Operation.period_savings(2026, 3), Movement.period_savings(2026, 3)
  end

  test "sum_expenses_by_type matches legacy on copied data" do
    op(Date.new(2026, 3, 5), 100, "-")
    op(Date.new(2026, 3, 6), 30, "+", type: @food)
    op(Date.new(2026, 3, 7), 50, "-", type: @fun)

    copy!

    assert_equal Operation.sum_expenses_by_type(Operation.by_month(2026, 3).to_a),
                 Movement.sum_expenses_by_type(Movement.by_month(2026, 3).to_a)
  end

  # --- direction rules (no legacy equivalent) ---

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

  test "limit methods match legacy Operation implementations" do
    type = Type.create!(name: "Parita Stat", spending_roof: 100, spending_limit: [
                          { "year" => 2026, "month" => 3, "amount" => 450 }
                        ])
    assert_equal Operation.limit_entries(type), Movement.limit_entries(type)
    assert_equal Operation.effective_monthly_limit(type, 2026, 5),
                 Movement.effective_monthly_limit(type, 2026, 5)
    assert_equal Operation.monthly_limit_avg_for_year(type, 2026),
                 Movement.monthly_limit_avg_for_year(type, 2026)
    assert_equal Operation.yearly_limit(type, 2026), Movement.yearly_limit(type, 2026)
  end
end
