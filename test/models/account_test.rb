require 'test_helper'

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

  test "operation account is optional" do
    op = operations(:two)
    assert_nil op.account_id
    op.account = accounts(:one)
    assert op.valid?
  end

  test "destroying an account nullifies its operations" do
    a = accounts(:one)
    op = operations(:one)
    op.update_column(:account_id, a.id)
    a.destroy
    assert_nil op.reload.account_id
  end
  test "cash defaults to false" do
    assert_equal false, Account.new(name: "Conto nuovo").cash?
  end

  test "destroying an account nullifies its withdrawals" do
    a = Account.create!(name: "Contanti tmp", kind: "cash")
    w = Withdrawal.create!(amount: 10, date: Date.today, user: users(:one), account: a)
    assert_no_difference('Withdrawal.count') do
      a.destroy
    end
    assert_nil w.reload.account_id
  end

  test "balance counts operations up to today only; future-dated operations are excluded by default" do
    travel_to Date.new(2026, 6, 15) do
      a = Account.create!(name: "Conto saldo", opening_balance: 1000, opening_date: Date.new(2026, 1, 1), allow_negative: true)
      type = types(:one)
      user = users(:one)
      Operation.create!(sign: '-', amount: 100, type: type, user: user, account: a, date: Date.new(2026, 6, 15))
      Operation.create!(sign: '-', amount: 50, type: type, user: user, account: a, date: Date.new(2026, 6, 14))
      Operation.create!(sign: '-', amount: 999, type: type, user: user, account: a, date: Date.new(2026, 6, 16))
      # default as_of = today: domani resta fuori
      assert_equal 850.0, a.balance.to_f
      assert_equal 850.0, a.balance(Date.new(2026, 6, 15)).to_f
      # con as_of futuro esplicito viene contata anche l'operazione di domani
      assert_equal(-149.0, a.balance(Date.new(2026, 6, 16)).to_f)
    end
  end
end
