require "test_helper"

# Target-balance adjustments and account destroy behavior on the unified model.
class MovementTargetBalanceTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @bank = accounts(:one)
    @cash = accounts(:cash)
    @bank.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    @cash.update!(opening_balance: 0, opening_date: Date.new(2027, 1, 1))
  end

  def new_movement(attrs)
    Movement.new({ user: @user, date: Date.new(2027, 1, 5), note: "agg" }.merge(attrs))
  end

  test "target_balance above the current balance enters the account" do
    m = new_movement(target_account_id: @bank.id, target_balance: 1120.50)
    assert m.valid?
    assert_equal 120.50, m.amount.to_f
    assert_equal @bank.id, m.to_account_id
    assert_nil m.from_account_id
  end

  test "target_balance below the current balance exits the account" do
    m = new_movement(target_account_id: @bank.id, target_balance: 940)
    assert m.valid?
    assert_equal 60, m.amount.to_f
    assert_equal @bank.id, m.from_account_id
    assert_nil m.to_account_id
  end

  test "target_balance equal to the current balance is invalid" do
    m = new_movement(target_account_id: @bank.id, target_balance: 1000)
    assert_not m.valid?
    assert_includes m.errors[:target_balance], "coincide con il saldo attuale del conto"
  end

  test "target_balance must be a finite number within the amount range" do
    ["NaN", "Infinity", "1e999", "abc", 10_000_000_000_000].each do |raw|
      m = new_movement(target_account_id: @bank.id, target_balance: raw)
      assert_not m.valid?, "expected #{raw.inspect} to be invalid"
      assert m.errors[:target_balance].any?, "expected target_balance error for #{raw.inspect}"
    end
  end

  test "target_balance requires an existing account" do
    m = new_movement(target_account_id: 0, target_balance: 1100)
    assert_not m.valid?
    assert m.errors[:account_id].any?
  end

  test "update from target_balance excludes itself from the reference balance" do
    m = Movement.create!(to_account: @bank, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "agg")
    m.update!(target_account_id: @bank.id, target_balance: 1200)
    assert_equal 200, m.reload.amount.to_f
    assert_equal @bank.id, m.to_account_id
    assert_equal 1200, @bank.balance(Date.new(2027, 1, 6)).round(2)
  end

  test "balance reflects movements in both directions" do
    assert_equal 1000, @bank.balance(Date.new(2027, 1, 4))
    Movement.create!(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 5), user: @user, note: "prelievo")
    assert_equal 800, @bank.balance(Date.new(2027, 1, 5))
    assert_equal 200, @cash.balance(Date.new(2027, 1, 5))
    assert_equal 1000, @bank.balance(Date.new(2027, 1, 4))
  end

  test "one-side movement changes only the target account balance" do
    Movement.create!(to_account: @bank, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "aggiustamento")
    assert_equal 1050, @bank.balance(Date.new(2027, 1, 6))
  end

  test "destroying an account preserves the direction of one-side movements" do
    debit = Movement.create!(from_account: @bank, amount: 100, date: Date.new(2027, 1, 5), user: @user,
                             type: types(:one), note: "uscita")
    credit = Movement.create!(to_account: @bank, amount: 40, date: Date.new(2027, 1, 6), user: @user,
                              type: types(:one), note: "entrata")
    transfer = Movement.create!(from_account: @bank, to_account: @cash, amount: 30, date: Date.new(2027, 1, 7),
                                user: @user, note: "giro")

    @bank.destroy!

    debit.reload
    assert debit.orphan?
    assert_equal "-", debit.sign
    assert_equal 100.0, Movement.signed_amount(debit)

    credit.reload
    assert credit.orphan?
    assert_equal "+", credit.sign

    transfer.reload
    assert_nil transfer.from_account_id
    assert_equal @cash.id, transfer.to_account_id
  end

  test "destroying an account keeps category-less adjustments valid with their sign" do
    adjustment = Movement.create!(from_account: @bank, amount: 25, date: Date.new(2027, 1, 5),
                                  user: @user, note: "prelievo bancomat")
    @bank.destroy!

    adjustment.reload
    assert adjustment.orphan?
    assert adjustment.adjustment?
    assert_equal "-", adjustment.sign
    assert adjustment.valid?, "the residual row must stay updatable: #{adjustment.errors.full_messages}"
  end
end
