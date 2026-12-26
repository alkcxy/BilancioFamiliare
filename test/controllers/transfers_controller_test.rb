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
    35.times { |i| Movement.create!(from_account: @bank, to_account: @cash, amount: 1, date: Date.new(2027, 1, 1) + i.days, user: @user, note: "t#{i}") }
    get transfers_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 30, json["per_page"]
    assert_equal 35, json["total"]
    assert_equal 30, json["transfers"].size
  end

  test "create with valid params returns 201" do
    assert_difference("Movement.count") do
      post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 200, date: "2027-01-05", note: "prelievo" } }, headers: @headers, as: :json
    end
    assert_response :created
    body = JSON.parse(response.body)
    assert_instance_of Float, body["amount"]
    assert_equal 200, body["amount"]
  end

  test "create with from == to returns 422 on to_account_id" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @bank.id, amount: 10, date: "2027-01-05" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert response.parsed_body.key?("to_account_id")
  end

  test "create with amount <= 0 returns 422" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 0, date: "2027-01-05" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "create with both accounts null returns 422 on base" do
    post transfers_path, params: { transfer: { amount: 10, date: "2027-01-05" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes response.parsed_body["base"].join, "serve almeno un conto, una categoria o un segno"
  end

  test "adjustment without note is 201: the note is optional everywhere" do
    assert_difference("Movement.count") do
      post transfers_path, params: { transfer: { to_account_id: @bank.id, amount: 50, date: "2027-01-06" } }, headers: @headers, as: :json
    end
    assert_response :created
    post transfers_path, params: { transfer: { to_account_id: @bank.id, amount: 50, date: "2027-01-06", note: "aggiustamento saldo" } }, headers: @headers, as: :json
    assert_response :created
  end

  test "normal transfer without note is 201: the note is optional everywhere" do
    assert_difference("Movement.count") do
      post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 50, date: "2027-01-06" } }, headers: @headers, as: :json
    end
    assert_response :created
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 50, date: "2027-01-06", note: "giroconto" } }, headers: @headers, as: :json
    assert_response :created
  end

  test "transfer that would overdraw the from account returns 422 without allow_negative" do
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 5000, date: "2027-01-05", note: "troppo" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_includes response.parsed_body["from_account_id"].join, "saldo del conto di uscita insufficiente"
  end

  test "update and destroy work" do
    t = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user, note: "x")
    patch transfer_path(t), params: { transfer: { note: "y" } }, headers: @headers, as: :json
    assert_response :success
    assert_equal "y", t.reload.note
    assert_difference("Movement.count", -1) do
      delete transfer_path(t), headers: @headers, as: :json
    end
    assert_response :no_content
  end

  test "unauthenticated gets 401" do
    get transfers_path, as: :json
    assert_response :unauthorized
  end

  test "create adjustment from target_balance above the current balance enters the account" do
    assert_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: 1120.50, date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
    end
    assert_response :created
    t = Movement.order(:id).last
    assert t.adjustment?
    assert_equal 120.50, t.amount.to_f
    assert_equal @bank.id, t.to_account_id
    assert_nil t.from_account_id
    assert_equal 1120.50, @bank.balance(Date.new(2027, 1, 5)).round(2)
  end

  test "create adjustment from target_balance below the current balance leaves the account" do
    post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: 940, date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
    assert_response :created
    t = Movement.order(:id).last
    assert_equal 60, t.amount.to_f
    assert_equal @bank.id, t.from_account_id
    assert_nil t.to_account_id
    assert_equal 940, @bank.balance(Date.new(2027, 1, 5)).round(2)
  end

  test "target_balance equal to the current balance returns 422 and creates nothing" do
    assert_no_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: 1000, date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
    assert response.parsed_body.key?("target_balance")
  end

  test "target_balance must be numeric" do
    assert_no_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: "abc", date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
    assert response.parsed_body.key?("target_balance")
  end

  test "target_balance requires an existing account_id" do
    assert_no_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: 0, target_balance: 1000, date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
    assert response.parsed_body.key?("account_id")
  end

  test "adjustment from target_balance does not require a note" do
    assert_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: 1100, date: "2027-01-05" } }, headers: @headers, as: :json
    end
    assert_response :created
  end

  test "target_balance below zero on an account without allow_negative returns 422" do
    assert_no_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: -50, date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
    assert response.parsed_body.key?("from_account_id")
  end

  test "target_balance NaN or Infinity returns 422, not 500" do
    %w[NaN Infinity 1e999 10000000000000].each do |raw|
      assert_no_difference("Movement.count") do
        post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: raw, date: "2027-01-05", note: "aggiustamento" } }, headers: @headers, as: :json
      end
      assert_response :unprocessable_content, "expected 422 for #{raw}"
      assert response.parsed_body.key?("target_balance"), "expected target_balance error for #{raw}"
    end
  end

  test "target_balance without date returns 422 and creates nothing" do
    assert_no_difference("Movement.count") do
      post transfers_path, params: { transfer: { account_id: @bank.id, target_balance: 1100, note: "aggiustamento" } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
  end

  test "update adjustment from target_balance excludes the adjustment itself from the reference balance" do
    t = Movement.create!(to_account: @bank, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "aggiustamento")
    patch transfer_path(t), params: { transfer: { account_id: @bank.id, target_balance: 1200, date: "2027-01-06", note: "agg 2" } }, headers: @headers, as: :json
    assert_response :success
    t.reload
    assert_equal 200, t.amount.to_f
    assert_equal @bank.id, t.to_account_id
    assert_nil t.from_account_id
    assert_equal "agg 2", t.note
    assert_equal 1200, @bank.balance(Date.new(2027, 1, 6)).round(2)
  end

  test "update adjustment from target_balance can flip the direction" do
    t = Movement.create!(to_account: @bank, amount: 50, date: Date.new(2027, 1, 6), user: @user, note: "aggiustamento")
    patch transfer_path(t), params: { transfer: { account_id: @bank.id, target_balance: 980, date: "2027-01-06", note: "agg 3" } }, headers: @headers, as: :json
    assert_response :success
    t.reload
    assert_equal 20, t.amount.to_f
    assert_equal @bank.id, t.from_account_id
    assert_nil t.to_account_id
  end

  test "index with q filters by note" do
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "girocontozzq")
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 6), user: @user, note: "altra nota")
    get transfers_path(q: "girocontozzq"), headers: @headers, as: :json
    assert_response :success
    notes = JSON.parse(response.body)["transfers"].map { |t| t["note"] }
    assert_includes notes, "girocontozzq"
    assert_not_includes notes, "altra nota"
  end

  test "index with q filters by from/to account name" do
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "zzq primo")
    Movement.create!(from_account: accounts(:two), to_account: @cash, amount: 10, date: Date.new(2027, 1, 6), user: @user, note: "zzq secondo")
    get transfers_path(q: "UniCredit"), headers: @headers, as: :json
    assert_response :success
    notes = JSON.parse(response.body)["transfers"].map { |t| t["note"] }
    assert_includes notes, "zzq primo"
    assert_not_includes notes, "zzq secondo"
  end

  test "index with q filters by category name" do
    cat = Type.create!(name: "ZZQCategoriaTrasferimenti")
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "zzq con cat", type: cat)
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 6), user: @user, note: "zzq senza cat")
    get transfers_path(q: "ZZQCategoriaTrasferimenti"), headers: @headers, as: :json
    assert_response :success
    notes = JSON.parse(response.body)["transfers"].map { |t| t["note"] }
    assert_includes notes, "zzq con cat"
    assert_not_includes notes, "zzq senza cat"
  end

  test "index with q matching nothing returns an empty list" do
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "zzq presente")
    get transfers_path(q: "ZZQNessunMatchPossibile"), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 0, json["total"]
    assert_equal [], json["transfers"]
  end

  test "index with q treats % and _ as literal characters" do
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "sconto 100% reale")
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 6), user: @user, note: "100 euro buoni")
    get transfers_path(q: "100%"), headers: @headers, as: :json
    assert_response :success
    notes = JSON.parse(response.body)["transfers"].map { |t| t["note"] }
    assert_includes notes, "sconto 100% reale"
    assert_not_includes notes, "100 euro buoni"
  end

  test "index with empty q returns the full list" do
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "zzq")
    get transfers_path(q: ""), headers: @headers, as: :json
    assert_response :success
    assert_equal Movement.transfers.count, JSON.parse(response.body)["total"]
  end

  test "index with q paginates the filtered results" do
    35.times { |i| Movement.create!(from_account: @bank, to_account: @cash, amount: 1, date: Date.new(2027, 1, 1) + i.days, user: @user, note: "ZZQPag #{i}") }
    get transfers_path(q: "ZZQPag", page: 1), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 35, json["total"]
    assert_equal 30, json["transfers"].size

    get transfers_path(q: "ZZQPag", page: 2), headers: @headers, as: :json
    assert_response :success
    json2 = JSON.parse(response.body)
    assert_equal 2, json2["page"]
    assert_equal 35, json2["total"]
    assert_equal 5, json2["transfers"].size
  end

  test "index with q shows the same shared data to every authenticated user" do
    Movement.create!(from_account: @bank, to_account: @cash, amount: 10, date: Date.new(2027, 1, 5), user: @user, note: "zzq condivisa")
    get transfers_path(q: "zzq condivisa"), headers: auth_headers(users(:two)), as: :json
    assert_response :success
    notes = JSON.parse(response.body)["transfers"].map { |t| t["note"] }
    assert_includes notes, "zzq condivisa"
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
    # keep the third fixture account out of the totals asserted below
    accounts(:two).update!(opening_balance: 0)
  end

  test "summary returns per-account balances, total and cash balance" do
    travel_to Date.new(2027, 6, 1) do
      Movement.create!(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 5), user: @user, note: "prelievo")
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
    Movement.create!(from_account: @bank, to_account: nil, amount: 100, type: type, user: @user, date: Date.new(2027, 1, 5))
    Movement.create!(from_account: @bank, to_account: @cash, amount: 200, date: Date.new(2027, 1, 6), user: @user, note: "prelievo")
    Movement.create!(to_account: @bank, amount: 30, date: Date.new(2027, 1, 7), user: @user, note: "aggiustamento")
    get movements_account_path(@bank), headers: @headers, as: :json
    assert_response :success
    rows = JSON.parse(response.body)["movements"]
    kinds = rows.map { |m| m["kind"] }
    assert_includes kinds, "operation"
    assert_includes kinds, "transfer"
    assert_includes kinds, "adjustment"
    operation = rows.find { |m| m["kind"] == "operation" }
    assert_equal(-100.0, operation["amount"].to_f)
    assert_equal "-", operation["sign"]
    assert_equal type.name, operation["type_name"]
    transfer = rows.find { |m| m["kind"] == "transfer" }
    assert_equal(-200.0, transfer["amount"].to_f)
    adjustment = rows.find { |m| m["kind"] == "adjustment" }
    assert_equal 30.0, adjustment["amount"].to_f
    assert_equal "+", adjustment["sign"]
  end

  test "create transfer with a category keeps it and stays a transfer" do
    type = types(:one)
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 200, date: "2027-01-05", note: "investimento", type_id: type.id } }, headers: @headers, as: :json
    assert_response :created
    movement = Movement.order(:id).last
    assert_equal type.id, movement.type_id
    assert movement.transfer?
    json = JSON.parse(response.body)
    assert_equal type.id, json["type_id"]
  end

  test "create accepts user_id and defaults to the current user without it" do
    other = users(:two)
    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 200, date: "2027-01-05", user_id: other.id } }, headers: @headers, as: :json
    assert_response :created
    assert_equal other.id, Movement.order(:id).last.user_id

    post transfers_path, params: { transfer: { from_account_id: @bank.id, to_account_id: @cash.id, amount: 100, date: "2027-01-06" } }, headers: @headers, as: :json
    assert_response :created
    assert_equal @user.id, Movement.order(:id).last.user_id
  end

  test "update with the same from and to account answers 422 and changes nothing" do
    transfer = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user, note: "prelievo")
    patch transfer_path(transfer), params: { transfer: { to_account_id: @bank.id } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert_equal @cash.id, transfer.reload.to_account_id
  end

  test "show emits the recurrence group for a master with an active rule" do
    master = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user)
    RecurrenceRule.create!(operation_id: master.id, active: true,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 5 })
    get transfer_path(master), headers: @headers, as: :json
    assert_response :success
    body = JSON.parse(response.body)
    assert_equal master.id, body["recurrence"]["master_id"]
    assert body["recurrence"].key?("planned")
    assert body["recurrence"].key?("suppressed")
  end

  test "show omits the recurrence group for a master with an inactive rule" do
    master = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user)
    RecurrenceRule.create!(operation_id: master.id, active: false,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 5 })
    get transfer_path(master), headers: @headers, as: :json
    assert_response :success
    assert_nil JSON.parse(response.body)["recurrence"]
  end

  test "show emits the recurrence group for a realized child of an inactive rule" do
    master = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user)
    RecurrenceRule.create!(operation_id: master.id, active: false,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 5 })
    child = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 2, 5),
                             user: @user, source_movement_id: master.id)
    get transfer_path(child), headers: @headers, as: :json
    assert_response :success
    assert_equal master.id, JSON.parse(response.body)["recurrence"]["master_id"]
  end

  test "show lists the other realized occurrences in the group, omitting itself" do
    master = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 1, 5), user: @user)
    RecurrenceRule.create!(operation_id: master.id, active: true,
                           rule: { "interval" => 1, "type" => 3, "day_of_month" => 5 })
    first = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 2, 5),
                             user: @user, source_movement_id: master.id)
    second = Movement.create!(from_account: @bank, to_account: @cash, amount: 100, date: Date.new(2027, 3, 5),
                              user: @user, source_movement_id: master.id)
    get transfer_path(first), headers: @headers, as: :json
    assert_response :success
    siblings = JSON.parse(response.body)["recurrence"]["siblings"]
    assert_equal([second.id], siblings.map { |s| s["id"] })
  end
end
