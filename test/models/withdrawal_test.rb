require 'test_helper'

class WithdrawalTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
  end

  test "valid withdrawal" do
    w = Withdrawal.new(amount: 100, date: Date.today, user: @user)
    assert w.valid?
  end

  test "invalid without amount" do
    w = Withdrawal.new(amount: nil, date: Date.today, user: @user)
    assert_not w.valid?
    assert w.errors[:amount].any?
  end

  test "invalid without date" do
    w = Withdrawal.new(amount: 100, date: nil, user: @user)
    assert_not w.valid?
    assert w.errors[:date].any?
  end

  test "invalid without user" do
    w = Withdrawal.new(amount: 100, date: Date.today, user_id: nil)
    assert_not w.valid?
    assert w.errors[:user_id].any?
  end

  test "note max length is 4000" do
    w = Withdrawal.new(amount: 100, date: Date.today, user: @user, note: "x" * 4001)
    assert_not w.valid?
    assert w.errors[:note].any?
  end

  test "extracts date components before save" do
    date = Date.new(2023, 7, 20)
    w = Withdrawal.create!(amount: 50, date: date, user: @user)
    assert_equal 2023, w.year
    assert_equal 7, w.month
    assert_equal 20, w.day
  end

  test "belongs to user" do
    w = withdrawals(:one)
    assert_kind_of User, w.user
  end

  test "has many operations" do
    w = withdrawals(:one)
    assert_includes w.operations, operations(:one)
  end

  test "destroying a withdrawal unlinks its operations and removes the join rows" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    op = Operation.create!(amount: 50, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: types(:one), withdrawal_ids: [w.id])
    assert_difference('OperationWithdrawal.count', -1) do
      w.destroy
    end
    assert_empty op.reload.withdrawal_ids
  end

  test "remaining_amount subtracts linked operations" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    Operation.create!(amount: 30, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: types(:one), withdrawal_ids: [w.id])
    assert_equal 70, w.remaining_amount
  end

  test "remaining_amount can exclude an already-linked operation" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    op = Operation.create!(amount: 30, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: types(:one), withdrawal_ids: [w.id])
    assert_equal 70, w.remaining_amount
    assert_equal 100, w.remaining_amount(except: op)
  end

  test "remaining_amount ignores linked income operations" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    Operation.create!(amount: 30, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: types(:one), withdrawal_ids: [w.id])
    income = Operation.create!(amount: 20, date: Date.today, sign: '+', user: @user, account: accounts(:one), type: types(:one))
    OperationWithdrawal.create!(operation: income, withdrawal: w)
    assert_equal 70, w.remaining_amount
  end

  test "complete flag is set automatically when the remaining reaches zero" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    assert_equal false, w.complete
    Operation.create!(amount: 100, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: types(:one), withdrawal_ids: [w.id])
    assert_equal true, w.reload.complete
  end

  test "complete flag is not unset automatically when a linked operation is removed" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    op = Operation.create!(amount: 100, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: types(:one), withdrawal_ids: [w.id])
    assert_equal true, w.reload.complete
    op.destroy
    assert_equal true, w.reload.complete
    assert_equal 100, w.remaining_amount
  end

  test "archiving a withdrawal also marks it complete so it stays visible in the archive list" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    w.update!(archive: true)
    assert_equal true, w.reload.complete
    assert_equal true, w.archive
  end
  test "auto defaults to false and account is optional" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user)
    assert_equal false, w.auto
    assert_nil w.account_id
  end

  test "can belong to an account" do
    account = accounts(:one)
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: account)
    assert_equal account, w.reload.account
  end
end
