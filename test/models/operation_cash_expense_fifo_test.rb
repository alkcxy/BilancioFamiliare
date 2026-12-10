require 'test_helper'

class OperationCashExpenseFifoTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @other = users(:two)
    @cash = accounts(:cash)
    @bank = accounts(:one)
    @expense_type = types(:one)
    OperationWithdrawal.delete_all
    Withdrawal.delete_all
  end

  def build_expense(amount:, account: @cash, withdrawal_ids: nil)
    op = Operation.new(sign: '-', amount: amount, date: Date.new(2026, 3, 5),
                       type: @expense_type, user: @user, account: account)
    op.withdrawal_ids = withdrawal_ids if withdrawal_ids
    op
  end

  test "cash expense without withdrawal_ids auto-links open withdrawals FIFO until covered" do
    old = Withdrawal.create!(amount: 50, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    mid = Withdrawal.create!(amount: 30, date: Date.new(2026, 2, 10), user: @user, account: accounts(:one))
    new = Withdrawal.create!(amount: 100, date: Date.new(2026, 3, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70)
    assert op.save
    assert_equal [old.id, mid.id], op.withdrawal_ids.sort
    assert_not_includes op.withdrawal_ids, new.id
  end

  test "withdrawals with the same date are linked in id order (tie-break)" do
    w1 = Withdrawal.create!(amount: 30, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    w2 = Withdrawal.create!(amount: 30, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 50)
    assert op.save
    assert_equal [w1.id, w2.id], op.withdrawal_ids.sort
  end

  test "cash expense auto-link stops as soon as the amount is covered" do
    w1 = Withdrawal.create!(amount: 100, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    w2 = Withdrawal.create!(amount: 100, date: Date.new(2026, 2, 2), user: @user, account: accounts(:one))
    op = build_expense(amount: 40)
    assert op.save
    assert_equal [w1.id], op.withdrawal_ids
  end

  test "cash expense that cannot be covered by open withdrawals is rejected without persisting links" do
    w = Withdrawal.create!(amount: 20, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70)
    assert_no_difference('OperationWithdrawal.count') do
      assert_not op.save
    end
    assert_equal [w.id], op.withdrawal_ids
    assert_includes op.errors[:withdrawal_ids], "i prelievi selezionati non coprono l'importo"
  end

  test "cash expense with no open withdrawals saves without links (same as the form)" do
    op = build_expense(amount: 70)
    assert op.save
    assert_empty op.withdrawal_ids
  end

  test "expense on a non-cash account does not auto-link withdrawals" do
    Withdrawal.create!(amount: 500, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70, account: @bank)
    assert op.save
    assert_empty op.withdrawal_ids
  end


  test "explicit withdrawal_ids on a cash expense are kept, not overwritten" do
    w1 = Withdrawal.create!(amount: 10, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    w2 = Withdrawal.create!(amount: 100, date: Date.new(2026, 2, 2), user: @user, account: accounts(:one))
    op = build_expense(amount: 70, withdrawal_ids: [w2.id])
    assert op.save
    assert_equal [w2.id], op.withdrawal_ids
    assert_not_includes op.withdrawal_ids, w1.id
  end

  test "complete and archived withdrawals are skipped by the auto-link" do
    complete = Withdrawal.create!(amount: 500, date: Date.new(2026, 1, 1), user: @user, account: accounts(:one), complete: true)
    archived = Withdrawal.create!(amount: 500, date: Date.new(2026, 1, 2), user: @user, account: accounts(:one), archive: true, complete: true)
    open = Withdrawal.create!(amount: 80, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70)
    assert op.save
    assert_equal [open.id], op.withdrawal_ids
    assert_not_includes op.withdrawal_ids, complete.id
    assert_not_includes op.withdrawal_ids, archived.id
  end

  test "withdrawals of another user are skipped by the auto-link" do
    Withdrawal.create!(amount: 500, date: Date.new(2026, 1, 1), user: @other)
    open = Withdrawal.create!(amount: 80, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70)
    assert op.save
    assert_equal [open.id], op.withdrawal_ids
  end

  test "already spent withdrawals (remaining 0) are skipped by the auto-link" do
    spent = Withdrawal.create!(amount: 50, date: Date.new(2026, 1, 1), user: @user, account: accounts(:one))
    Operation.create!(sign: '-', amount: 50, date: Date.new(2026, 1, 2),
                      type: @expense_type, user: @user, account: accounts(:one), withdrawal_ids: [spent.id])
    open = Withdrawal.create!(amount: 80, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70)
    assert op.save
    assert_equal [open.id], op.withdrawal_ids
  end

  test "updating a cash expense does not re-run the auto-link" do
    w = Withdrawal.create!(amount: 500, date: Date.new(2026, 2, 1), user: @user, account: accounts(:one))
    op = build_expense(amount: 70)
    assert op.save
    assert_equal [w.id], op.withdrawal_ids
    op.note = 'aggiornata'
    assert op.save
    assert_equal [w.id], op.reload.withdrawal_ids
  end

  test "cash income is not affected by the expense auto-link" do
    income_type = types(:two)
    op = Operation.new(sign: '+', amount: 100, date: Date.new(2026, 3, 5),
                       type: income_type, user: @user, account: @cash)
    assert op.save
    assert_equal 1, op.reload.withdrawal_ids.size
    assert Withdrawal.exists?(op.withdrawal_ids.first)
  end
end
