require "test_helper"

class AccountTest < ActiveSupport::TestCase
  test "valid account with iban" do
    assert Account.new(name: "Carta Amex", iban: "IT02L0542811101000000000001").valid?
  end

  test "iban is optional" do
    assert Account.new(name: "Contanti").valid?
  end

  test "iban is free-form: no format or uniqueness validation" do
    assert Account.new(name: "X", iban: "non un iban").valid?
    Account.create!(name: "Conto A", iban: "123")
    assert Account.new(name: "Conto B", iban: "123").valid?
    assert Account.new(name: "Conto C", iban: "").valid?
  end

  test "name is required" do
    assert_not Account.new(iban: "IT02L0542811101000000000001").valid?
  end

  test "name is unique case-insensitively" do
    Account.create!(name: "Banca Popolare")
    assert_not Account.new(name: "banca popolare").valid?
  end

  test "account is optional on a movement (orphan with category and sign)" do
    op = Movement.new(amount: 10, date: Date.new(2026, 3, 15), user: users(:one), type: types(:one), sign: "-")
    assert_nil op.account_id
    assert op.valid?
    # assigning a side turns it into a non-orphan: the stored sign must be cleared
    op.from_account = accounts(:one)
    op.sign = nil
    assert op.valid?
  end

  test "destroying an account turns its one-side movements into orphans keeping the direction" do
    a = accounts(:one)
    op = Movement.create!(from_account: a, type: types(:one), user: users(:one), amount: 10, date: Date.new(2026, 3, 15))
    a.destroy
    assert_nil op.reload.account_id
    assert op.reload.orphan?
    assert_equal "-", op.reload.sign
  end
  test "cash defaults to false" do
    assert_equal false, Account.new(name: "Conto nuovo").cash?
  end

  test "last_activity_date is the max date of operations and transfers (both directions) on the account" do
    a = Account.create!(name: "Broker", kind: "investment", opening_balance: 0, opening_date: Date.new(2026, 1, 1))
    b = Account.create!(name: "Banca", opening_balance: 1000, opening_date: Date.new(2026, 1, 1))
    type = types(:one)
    user = users(:one)
    Movement.create!(to_account: a, amount: 100, type: type, user: user, date: Date.new(2026, 3, 10))
    Movement.create!(from_account: a, amount: 10, type: type, user: user, date: Date.new(2026, 5, 20))
    Movement.create!(from_account: b, to_account: a, amount: 500, date: Date.new(2026, 6, 2), user: user, note: "giroconto")
    assert_equal Date.new(2026, 6, 2), a.last_activity_date
    map = Account.last_activity_map
    assert_equal Date.new(2026, 6, 2), map[a.id]
    assert_equal Date.new(2026, 6, 2), map[b.id]
    assert_nil map[999_999]
  end

  test "last_activity_date falls back to opening_date when there are no operations or transfers" do
    a = Account.create!(name: "Broker nuovo", kind: "investment", opening_balance: 5000, opening_date: Date.current)
    assert_equal Date.current, a.last_activity_date
    assert_equal Date.current, Account.last_activity_map[a.id]
  end

  test "balance counts operations up to today only; future-dated operations are excluded by default" do
    travel_to Date.new(2026, 6, 15) do
      a = Account.create!(name: "Conto saldo", opening_balance: 1000, opening_date: Date.new(2026, 1, 1), allow_negative: true)
      type = types(:one)
      user = users(:one)
      Movement.create!(from_account: a, amount: 100, type: type, user: user, date: Date.new(2026, 6, 15))
      Movement.create!(from_account: a, amount: 50, type: type, user: user, date: Date.new(2026, 6, 14))
      Movement.create!(from_account: a, amount: 999, type: type, user: user, date: Date.new(2026, 6, 16))
      # default as_of = today: domani resta fuori
      assert_equal 850.0, a.balance.to_f
      assert_equal 850.0, a.balance(Date.new(2026, 6, 15)).to_f
      # con as_of futuro esplicito viene contata anche l'operazione di domani
      assert_equal(-149.0, a.balance(Date.new(2026, 6, 16)).to_f)
    end
  end

  test "saving an operation touches its account so cached balances invalidate" do
    a = Account.create!(name: "Conto Touch Zq9", opening_balance: 0, opening_date: Date.today)
    before = a.updated_at
    sleep 0.01
    Movement.create!(amount: 50, date: Date.today, to_account: a, user: users(:one), type: types(:one))
    assert a.reload.updated_at > before
  end

  test "saving a transfer touches both accounts" do
    from = Account.create!(name: "Banca Tz7", opening_balance: 1000, opening_date: Date.today)
    to = Account.create!(name: "Contanti Tz7", opening_balance: 0, opening_date: Date.today)
    b_from = from.updated_at
    b_to = to.updated_at
    sleep 0.01
    Movement.create!(from_account: from, to_account: to, amount: 100, date: Date.today, user: users(:one), note: "test")
    assert from.reload.updated_at > b_from
    assert to.reload.updated_at > b_to
  end
end
