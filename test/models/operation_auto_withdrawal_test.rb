require 'test_helper'

class OperationAutoWithdrawalTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @cash = accounts(:cash)
    @bank = accounts(:one)
    @income_type = types(:two)
    @expense_type = types(:one)
  end

  def build_income(account:, sign: '+', amount: 100)
    Operation.new(sign: sign, amount: amount, date: Date.new(2026, 2, 10),
                  type: @income_type, user: @user, account: account, note: 'introito')
  end

  test "cash income creates an auto withdrawal linked to the operation" do
    op = nil
    assert_difference('Withdrawal.count', 1) do
      op = build_income(account: @cash)
      op.save!
    end
    w = Withdrawal.order(:id).last
    assert_equal true, w.auto
    assert_equal @user.id, w.user_id
    assert_equal op.amount, w.amount
    assert_equal op.date, w.date
    assert_equal @cash.id, w.account_id
    assert_includes op.withdrawals.reload.map(&:id), w.id
    assert OperationWithdrawal.exists?(operation_id: op.id, withdrawal_id: w.id)
  end

  test "income on a non-cash account creates no withdrawal" do
    assert_no_difference('Withdrawal.count') do
      build_income(account: @bank).save!
    end
  end

  test "income on a non-cash account (cash false) creates no withdrawal" do
    non_cash = accounts(:two)
    assert_equal false, non_cash.cash?
    assert_no_difference('Withdrawal.count') do
      build_income(account: non_cash).save!
    end
  end

  test "expense on a cash account creates no withdrawal" do
    assert_no_difference('Withdrawal.count') do
      build_income(account: @cash, sign: '-', amount: 40).save!
    end
  end


  test "updating the operation does not duplicate the auto withdrawal" do
    op = build_income(account: @cash)
    op.save!
    assert_no_difference('Withdrawal.count') do
      op.update!(amount: 150, note: 'aggiornato')
    end
    w = Withdrawal.order(:id).last
    assert_equal true, w.auto
    assert_includes op.reload.withdrawal_ids, w.id
  end

  test "destroying the operation removes the orphaned auto withdrawal" do
    op = build_income(account: @cash)
    op.save!
    w = Withdrawal.order(:id).last
    assert_difference('Withdrawal.count', -1) do
      op.destroy
    end
    assert_not Withdrawal.exists?(w.id)
  end

  test "destroying the operation never removes manual withdrawals" do
    op = build_income(account: @cash)
    op.save!
    manual = Withdrawal.create!(amount: 50, date: op.date, user: @user, account: accounts(:one))
    assert_difference('Withdrawal.count', -1) do
      op.destroy
    end
    assert Withdrawal.exists?(manual.id)
  end

  test "an auto withdrawal still linked to another operation survives the destroy" do
    op = build_income(account: @cash)
    op.save!
    w = Withdrawal.order(:id).last
    Operation.create!(sign: '-', amount: 20, date: Date.new(2026, 2, 11),
                      type: @expense_type, user: @user, account: accounts(:one), withdrawal_ids: [w.id])
    assert_no_difference('Withdrawal.count') do
      op.destroy
    end
    assert Withdrawal.exists?(w.id)
  end

  test "an auto withdrawal of another user cannot be linked to an expense" do
    op = build_income(account: @cash)
    op.save!
    w = Withdrawal.order(:id).last
    other = users(:two)
    expense = Operation.new(sign: '-', amount: 20, date: Date.new(2026, 2, 12),
                            type: @expense_type, user: other, withdrawal_ids: [w.id])
    assert_not expense.save
    assert_includes expense.errors[:withdrawal_ids], 'prelievo di un altro utente'
  end

  test "an expense cannot overspend an auto withdrawal (remaining coverage applies)" do
    op = build_income(account: @cash, amount: 100)
    op.save!
    w = Withdrawal.order(:id).last
    expense = Operation.new(sign: '-', amount: 150, date: Date.new(2026, 2, 12),
                            type: @expense_type, user: @user, account: accounts(:one), withdrawal_ids: [w.id])
    assert_not expense.save
    assert_includes expense.errors[:withdrawal_ids], "i prelievi selezionati non coprono l'importo"
  end

  test "destroying a cash account nullifies the withdrawal account instead of deleting the withdrawal" do
    op = build_income(account: @cash)
    op.save!
    w = Withdrawal.order(:id).last
    assert_no_difference('Withdrawal.count') do
      @cash.destroy
    end
    assert_nil w.reload.account_id
  end

  test "cash income linked to an existing withdrawal does not create an auto withdrawal" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = build_income(account: @cash, amount: 100)
    op.withdrawal_ids = [w.id]
    assert_no_difference('Withdrawal.count') { op.save! }
    assert_includes op.withdrawals.reload.map(&:id), w.id
  end

  test "income cannot link a withdrawal with a different amount" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = build_income(account: @cash, amount: 50)
    op.withdrawal_ids = [w.id]
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "income cannot link a withdrawal already linked to another income" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    first = build_income(account: @cash, amount: 100)
    first.withdrawal_ids = [w.id]
    first.save!
    second = build_income(account: @cash, amount: 100)
    second.withdrawal_ids = [w.id]
    assert_not second.valid?
    assert second.errors[:withdrawal_ids].any?
  end

  test "income cannot link a complete withdrawal" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one), complete: true)
    op = build_income(account: @cash, amount: 100)
    op.withdrawal_ids = [w.id]
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "income cannot link another user's withdrawal" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: users(:two))
    op = build_income(account: @cash, amount: 100)
    op.withdrawal_ids = [w.id]
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "an existing income link stays valid on update even if the withdrawal became complete" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = build_income(account: @cash, amount: 100)
    op.withdrawal_ids = [w.id]
    op.save!
    w.update!(complete: true)
    op.note = 'aggiornata'
    assert op.valid?
    assert op.save
  end

  test "income cannot link two withdrawals" do
    w1 = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    w2 = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = build_income(account: @cash, amount: 100)
    op.withdrawal_ids = [w1.id, w2.id]
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end

  test "changing the amount of a linked income is rejected (withdrawal amount must match)" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    op = build_income(account: @cash, amount: 100)
    op.withdrawal_ids = [w.id]
    op.save!
    op.amount = 50
    assert_not op.valid?
    assert op.errors[:withdrawal_ids].any?
  end
end
