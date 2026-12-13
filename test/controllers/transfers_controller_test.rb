require "test_helper"

class TransfersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    @bank = accounts(:one)
    @cash = accounts(:cash)
    @bank.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    @cash.update!(opening_balance: 0, opening_date: Date.new(2027, 1, 1))
  end

  test "index is paginated" do
    35.times { |i| Transfer.create!(from_account: @bank, to_account: @cash, amount: 1, date: Date.new(2027, 1, 1) + i.days, user: @user, note: "t#{i}") }
    get transfers_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 30, json["per_page"]
    assert_equal 35, json["total"]
    assert_equal 30, json["transfers"].size
  end

  test "create with valid params returns 201" do
    assert_difference("Transfer.count") do
      post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 200, date: "2027-01-05", note: "prelievo" } }, headers: @headers, as: :json
    end
    assert_response :created
    assert_equal 200, JSON.parse(response.body)["amount"].to_f
  end

  test "create with from == to returns 422" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @bank.id, amount: 10, date: "2027-01-05" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "create with amount <= 0 returns 422" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 0, date: "2027-01-05" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "create with both accounts null returns 422" do
    post transfers_path, params: { transfer: { amount: 10, date: "2027-01-05" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "adjustment without note returns 422, with note is 201" do
    post transfers_path, params: { transfer: { to_account_id: @bank.id, amount: 50, date: "2027-01-06" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    post transfers_path, params: { transfer: { to_account_id: @bank.id, amount: 50, date: "2027-01-06", note: "aggiustamento saldo" } }, headers: @headers, as: :json
    assert_response :created
  end

  test "normal transfer without note returns 422 with a note error, with note is 201" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 50, date: "2027-01-06" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes response.parsed_body["note"], "obbligatoria"
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 50, date: "2027-01-06", note: "giroconto" } }, headers: @headers, as: :json
    assert_response :created
  end

  test "transfer that would overdraw the from account returns 422 without allow_negative" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 5000, date: "2027-01-05", note: "troppo" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "update and destroy work" do
    t = Transfer.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user, note: "x")
    patch transfer_path(t), params: { transfer: { note: "y" } }, headers: @headers, as: :json
    assert_response :success
    assert_equal "y", t.reload.note
    assert_difference("Transfer.count", -1) do
      delete transfer_path(t), headers: @headers, as: :json
    end
    assert_response :no_content
  end

  test "unauthenticated gets 401" do
    get transfers_path, as: :json
    assert_response :unauthorized
  end
end

class AccountsBalanceTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    @bank = accounts(:one)
    @cash = accounts(:cash)
    @bank.update!(opening_balance: 1000, opening_date: Date.new(2027, 1, 1))
    @cash.update!(opening_balance: 0, opening_date: Date.new(2027, 1, 1))
  end

  test "summary returns per-account balances, total and cash balance" do
    travel_to Date.new(2027, 6, 1) do
      Transfer.create!(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 5), user: @user, note: "prelievo")
      get summary_accounts_path, headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      by_id = json["accounts"].index_by { |a| a["id"] }
      assert_equal 800, by_id[@bank.id]["balance"]
      assert_equal 200, by_id[@cash.id]["balance"]
      assert_equal 1000, json["total_balance"]
      assert_equal 200, json["cash_balance"]
    end
  end

  test "account show includes balance" do
    travel_to Date.new(2027, 6, 1) do
      get account_path(@bank), headers: @headers, as: :json
      assert_response :success
      assert_equal 1000, JSON.parse(response.body)["balance"]
    end
  end

  test "movements lists operations and transfers on the account" do
    type = types(:one)
    Operation.create!(sign: "-", amount: 100, type: type, user: @user, date: Date.new(2027, 1, 5), account: @bank)
    Transfer.create!(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 6), user: @user, note: "prelievo")
    get movements_account_path(@bank), headers: @headers, as: :json
    assert_response :success
    kinds = JSON.parse(response.body)["movements"].map { |m| m["kind"] }
    assert_includes kinds, "operation"
    assert_includes kinds, "transfer"
  end
end
