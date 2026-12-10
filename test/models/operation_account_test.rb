require 'test_helper'

class OperationAccountTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @type = types(:one)
    @bank = accounts(:one)
    @cash = accounts(:cash)
    @bank.update!(opening_balance: 500, opening_date: Date.new(2027, 1, 1))
    @cash.update!(opening_balance: 100, opening_date: Date.new(2027, 1, 1))
  end

  test 'create requires account_id' do
    op = Operation.new(sign: '-', amount: 10, type: @type, user: @user, date: Date.new(2027, 1, 5))
    assert_not op.valid?
    op.account = @bank
    assert op.valid?
  end

  test 'update cannot remove an existing account_id' do
    op = Operation.create!(sign: '-', amount: 10, type: @type, user: @user, account: accounts(:one), date: Date.new(2027, 1, 5), account: @bank)
    op.account_id = nil
    assert_not op.valid?
    op.reload
    op.note = 'edit ok'
    assert op.valid?
  end

  test 'debit cannot drive account balance below zero without allow_negative' do
    op = Operation.new(sign: '-', amount: 600, type: @type, user: @user, account: accounts(:one), date: Date.new(2027, 1, 5), account: @bank)
    assert_not op.valid?
    @bank.update!(allow_negative: true)
    assert op.valid?
  end

  test 'balance includes operations on the account' do
    Operation.create!(sign: '-', amount: 200, type: @type, user: @user, account: accounts(:one), date: Date.new(2027, 1, 5), account: @bank)
    Operation.create!(sign: '+', amount: 50, type: @type, user: @user, account: accounts(:one), date: Date.new(2027, 1, 6), account: @bank)
    assert_equal 350, @bank.balance(Date.new(2027, 1, 6))
  end

  test 'operations before opening_date do not affect the balance' do
    Operation.create!(sign: '-', amount: 999, type: @type, user: @user, account: accounts(:one), date: Date.new(2026, 12, 31), account: @bank)
    assert_equal 500, @bank.balance(Date.new(2027, 1, 6))
    assert_equal 500, @bank.balance(Date.new(2026, 12, 31)) # before opening: opening not counted
  end

  test 'cash expense beyond cash balance is rejected from opening_date on' do
    op = Operation.new(sign: '-', amount: 150, type: @type, user: @user, account: accounts(:one), date: Date.new(2027, 1, 5), account: @cash)
    assert_not op.valid?
  end

  test 'cash callbacks are skipped from opening_date on (no auto withdrawal for cash income)' do
    op = Operation.create!(sign: '+', amount: 50, type: @type, user: @user, account: accounts(:one), date: Date.new(2027, 1, 5), account: @cash)
    assert_equal 0, op.withdrawals.count
    assert_equal 150, @cash.balance(Date.new(2027, 1, 5))
  end
end
