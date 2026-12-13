require "test_helper"

class TransferTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @bank = accounts(:one)
    @cash = accounts(:cash)
    @bank.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    @cash.update!(opening_balance: 0, opening_date: Date.new(2027, 1, 1))
  end

  test "valid transfer between two accounts" do
    t = Transfer.new(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 5), user: @user, note: "prelievo")
    assert t.valid?
  end

  test "amount must be positive" do
    t = Transfer.new(from_account: @bank, to_account: @cash, amount: 0, date: Date.new(2027, 1, 5), user: @user)
    assert_not t.valid?
    t.amount = -10
    assert_not t.valid?
  end

  test "from and to must differ when both present" do
    t = Transfer.new(from_account: @bank, to_account: @bank, amount: 10, date: Date.new(2027, 1, 5), user: @user)
    assert_not t.valid?
  end

  test "at least one account is required" do
    t = Transfer.new(amount: 10, date: Date.new(2027, 1, 5), user: @user)
    assert_not t.valid?
  end

  test "a note is always required, also for normal transfers and adjustments" do
    t = Transfer.new(from_account: @bank, to_account: @cash, amount: 50, date: Date.new(2027, 1, 5), user: @user)
    assert_not t.valid?
    assert_includes t.errors[:note], "obbligatoria"
    t.note = "giroconto"
    assert t.valid?

    a = Transfer.new(to_account: @bank, amount: 50, date: Date.new(2027, 1, 5), user: @user)
    assert_not a.valid?
    a.note = "aggiustamento saldo reale"
    assert a.valid?
    assert a.adjustment?
  end

  test "sets year month day from date" do
    t = Transfer.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 2, 3), user: @user, note: "x")
    assert_equal 2027, t.year
    assert_equal 2, t.month
    assert_equal 3, t.day
  end

  test "from account balance cannot go negative without allow_negative" do
    t = Transfer.new(from_account: @bank, to_account: @cash, amount: 1500, date: Date.new(2027, 1, 5), user: @user, note: "troppo")
    assert_not t.valid?
    @bank.update!(allow_negative: true)
    assert t.valid?
  end

  test "balance reflects transfers" do
    assert_equal 1000, @bank.balance(Date.new(2027, 1, 4))
    Transfer.create!(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 5), user: @user, note: "prelievo")
    assert_equal 800, @bank.balance(Date.new(2027, 1, 5))
    assert_equal 200, @cash.balance(Date.new(2027, 1, 5))
    assert_equal 1000, @bank.balance(Date.new(2027, 1, 4)) # prima del transfer
  end

  test "adjustment changes only the target account balance" do
    Transfer.create!(to_account: @bank, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "aggiustamento")
    assert_equal 1050, @bank.balance(Date.new(2027, 1, 6))
  end
end
