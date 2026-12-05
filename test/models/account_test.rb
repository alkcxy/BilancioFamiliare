require 'test_helper'

class AccountTest < ActiveSupport::TestCase
  test "valid account with iban" do
    assert Account.new(name: "Carta Amex", iban: "IT02L0542811101000000000001").valid?
  end

  test "iban is optional" do
    assert Account.new(name: "Contanti").valid?
  end

  test "iban is normalized (spaces stripped, upcased) before validation" do
    a = Account.create!(name: "Conto", iban: "it03 L0542 8111 0100 0000 0000 02")
    assert_equal "IT03L0542811101000000000002", a.iban
  end

  test "name is required" do
    assert_not Account.new(iban: "IT02L0542811101000000000001").valid?
  end

  test "name is unique case-insensitively" do
    Account.create!(name: "Banca Popolare", iban: "IT02L0542811101000000000001")
    assert_not Account.new(name: "banca popolare", iban: "IT02L0542811101000000000010").valid?
  end

  test "iban is unique case-insensitively" do
    Account.create!(name: "Conto A", iban: "IT02L0542811101000000000001")
    assert_not Account.new(name: "Conto B", iban: "it60x0542811101000000123456").valid?
  end

  test "iban must match the IBAN format when present" do
    assert_not Account.new(name: "X", iban: "123").valid?
    assert_not Account.new(name: "X", iban: "IT02L0542811101000000000001EXTRAEXTRAEXTRAEXTRAEXTRALONG").valid?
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
end
