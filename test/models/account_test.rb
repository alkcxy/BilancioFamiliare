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
end
