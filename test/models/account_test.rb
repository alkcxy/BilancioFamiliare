require 'test_helper'

class AccountTest < ActiveSupport::TestCase
  test "valid account" do
    assert Account.new(name: "Carta Amex", kind: "card").valid?
  end

  test "kind defaults to other" do
    assert_equal "other", Account.new(name: "Contanti").kind
  end

  test "name is required" do
    assert_not Account.new(kind: "bank").valid?
  end

  test "name is unique case-insensitively" do
    Account.create!(name: "Banca Popolare", kind: "bank")
    assert_not Account.new(name: "banca popolare", kind: "bank").valid?
  end

  test "kind must be a known value" do
    assert_not Account.new(name: "X", kind: "alien").valid?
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
