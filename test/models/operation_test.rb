require 'test_helper'

class OperationTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @type = types(:one)
  end

  test "valid operation" do
    op = Operation.new(
      amount: 100,
      date: Date.today,
      sign: '+',
      user: @user, account: accounts(:one),
      type: @type
    )
    assert op.valid?
  end

  test "invalid without amount" do
    op = Operation.new(amount: nil)
    assert_not op.valid?
    assert op.errors[:amount].any?
  end

  test "extracts date components before save" do
    date = Date.new(2023, 5, 15)
    op = Operation.create!(
      amount: 50,
      date: date,
      sign: '-',
      user: @user, account: accounts(:one),
      type: @type
    )
    assert_equal 2023, op.year
    assert_equal 5, op.month
    assert_equal 15, op.day
  end

  test "withdrawal link is optional" do
    op = Operation.new(amount: 100, date: Date.today, sign: '+', user: @user, account: accounts(:one), type: @type)
    assert op.valid?
  end

  test "can link multiple withdrawals of the same user when their remaining covers the amount" do
    w1 = Withdrawal.create!(amount: 60, date: Date.today, user: @user, account: accounts(:one))
    w2 = Withdrawal.create!(amount: 60, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.new(amount: 100, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w1.id, w2.id])
    assert op.valid?
  end

  test "rejects when the selected withdrawals do not cover the amount" do
    w = Withdrawal.create!(amount: 50, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.new(amount: 100, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "rejects a withdrawal of another user" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: users(:two))
    op = Operation.new(amount: 50, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "rejects a complete withdrawal" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one), complete: true)
    op = Operation.new(amount: 10, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "updating a linked operation does not count its own amount twice" do
    w = Withdrawal.create!(amount: 30, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.create!(amount: 30, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    op.reload
    assert op.update(note: 'updated')
  end

  test "destroying a linked operation removes the join rows" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.create!(amount: 50, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    assert_difference('OperationWithdrawal.count', -1) do
      op.destroy
    end
    assert_equal 100, w.reload.remaining_amount
  end

  test "rejects withdrawal links on an income operation" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.new(amount: 10, date: Date.today, sign: '+', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "assigning a nonexistent withdrawal id raises RecordNotFound" do
    assert_raises(ActiveRecord::RecordNotFound) do
      Operation.new(amount: 10, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [0])
    end
  end

  test "updating the amount of a linked operation completes the withdrawal when nothing remains" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.create!(amount: 50, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    assert_equal false, w.reload.complete
    op.update!(amount: 100)
    assert_equal true, w.reload.complete
  end

  test "changing the user of a linked operation is rejected even if the link already exists" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = Operation.create!(amount: 50, date: Date.today, sign: '-', user: @user, account: accounts(:one), type: @type, withdrawal_ids: [w.id])
    op.user_id = users(:two).id
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "scope by_month" do
    Operation.create!(amount: 10, date: Date.new(2023, 1, 1), sign: '+', user: @user, account: accounts(:one), type: @type)
    Operation.create!(amount: 20, date: Date.new(2023, 1, 15), sign: '+', user: @user, account: accounts(:one), type: @type)
    Operation.create!(amount: 30, date: Date.new(2023, 2, 1), sign: '+', user: @user, account: accounts(:one), type: @type)

    assert_equal 2, Operation.by_month(2023, 1).count
    assert_equal 1, Operation.by_month(2023, 2).count
  end

  test "scope by_month_and_sign filters by sign" do
    Operation.create!(amount: 100, date: Date.new(2023, 3, 1), sign: '+', user: @user, account: accounts(:one), type: @type)
    Operation.create!(amount: 200, date: Date.new(2023, 3, 5), sign: '-', user: @user, account: accounts(:one), type: @type)
    Operation.create!(amount: 300, date: Date.new(2023, 3, 10), sign: '+', user: @user, account: accounts(:one), type: @type)

    plus_ops = Operation.by_month_and_sign(2023, 3, '+')
    minus_ops = Operation.by_month_and_sign(2023, 3, '-')

    assert plus_ops.all? { |op| op.sign == '+' }
    assert minus_ops.all? { |op| op.sign == '-' }
    assert_equal 2, plus_ops.count
    assert_equal 1, minus_ops.count
  end

  test "maximum_update without year returns global maximum" do
    result = Operation.maximum_update(nil)
    assert_not_nil result
  end

  test "maximum_update with year returns scoped maximum" do
    Operation.create!(amount: 10, date: Date.new(2023, 1, 1), sign: '+', user: @user, account: accounts(:one), type: @type)
    result = Operation.maximum_update(2023)
    assert_not_nil result
    assert_nil Operation.maximum_update(1900)
  end

  test "belongs to type" do
    op = operations(:one)
    assert_kind_of Type, op.type
  end

  test "belongs to user" do
    op = operations(:one)
    assert_kind_of User, op.user
  end

  test "rejects orphan type_id via foreign key" do
    op = operations(:one)
    assert_raises(ActiveRecord::InvalidForeignKey) do
      Operation.insert!({ sign: '-', amount: 10, type_id: 999_999, user_id: op.user_id, account_id: accounts(:one).id, date: Date.current,
                          year: Date.current.year, month: Date.current.month, day: Date.current.day })
    end
  end

  test "rejects orphan user_id via foreign key" do
    op = operations(:one)
    assert_raises(ActiveRecord::InvalidForeignKey) do
      Operation.insert!({ sign: '-', amount: 10, type_id: op.type_id, user_id: 999_999, account_id: accounts(:one).id, date: Date.current,
                          year: Date.current.year, month: Date.current.month, day: Date.current.day })
    end
  end
end
