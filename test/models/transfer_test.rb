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

  test "target_balance derives amount and side from the balance on the date" do
    t = Transfer.new(account_id: @bank.id, target_balance: 1120.50, date: Date.new(2027, 1, 5), user: @user, note: "agg")
    assert t.valid?
    assert_equal 120.50, t.amount.to_f
    assert_equal @bank.id, t.to_account_id
    assert_nil t.from_account_id

    t2 = Transfer.new(account_id: @bank.id, target_balance: 940, date: Date.new(2027, 1, 5), user: @user, note: "agg")
    assert t2.valid?
    assert_equal 60, t2.amount.to_f
    assert_equal @bank.id, t2.from_account_id
    assert_nil t2.to_account_id
  end

  test "target_balance equal to the current balance is invalid" do
    t = Transfer.new(account_id: @bank.id, target_balance: 1000, date: Date.new(2027, 1, 5), user: @user, note: "agg")
    assert_not t.valid?
    assert_includes t.errors[:target_balance], "coincide con il saldo attuale del conto"
  end

  test "target_balance must be a finite number within the amount range" do
    ["NaN", "Infinity", "1e999", "abc", 10_000_000_000_000].each do |raw|
      t = Transfer.new(account_id: @bank.id, target_balance: raw, date: Date.new(2027, 1, 5), user: @user, note: "agg")
      assert_not t.valid?, "expected #{raw.inspect} to be invalid"
      assert t.errors[:target_balance].any?, "expected target_balance error for #{raw.inspect}"
    end
  end

  test "target_balance requires an existing account" do
    t = Transfer.new(account_id: 0, target_balance: 1100, date: Date.new(2027, 1, 5), user: @user, note: "agg")
    assert_not t.valid?
    assert t.errors[:account_id].any?
  end

  test "update from target_balance excludes itself from the reference balance" do
    t = Transfer.create!(to_account: @bank, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "agg")
    t.update!(account_id: @bank.id, target_balance: 1200)
    assert_equal 200, t.reload.amount.to_f
    assert_equal @bank.id, t.to_account_id
    assert_equal 1200, @bank.balance(Date.new(2027, 1, 6)).round(2)
  end
end
