require "test_helper"

class OperationsSpendingLimitStatusTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "returns cap, month/year totals and the effective limit for the form warnings" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Spesa A", spending_roof: 100)
      t.update_column(:spending_limit, { "1" => { "year" => 2026, "month" => 7, "amount" => 400 } })
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t, user: @user, amount: 60, date: Date.new(2026, 6, 3))
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t, user: @user, amount: 40, date: Date.new(2026, 6, 10))
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t, user: @user, amount: 200, date: Date.new(2026, 2, 10))
      # another type's june spending must not count
      t2 = Type.create!(name: "Altro")
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t2, user: @user, amount: 999, date: Date.new(2026, 6, 5))

      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "-"), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal 150.0, json["total_month"].to_f # 60 + 40 + 50
      # year total 300 + 50 = 350, max month with spending = 6 -> avg = 350 / 6
      assert_in_delta 58.33, json["avg_month"].to_f, 0.01
      assert_equal 0, json["cap"] # roof 100 < total 150
      assert_nil json["limit"] # no dated entry effective in june
      assert_equal 100.0, json["roof"].to_f
    end
  end

  test "cap is 1 when a dated limit below the total applies, and limit carries amount and from" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Spesa A", spending_roof: 500)
      t.update_column(:spending_limit, { "1" => { "year" => 2026, "month" => 6, "amount" => 100 } })
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t, user: @user, amount: 120, date: Date.new(2026, 6, 10))

      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "-"), headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_equal 1, json["cap"]
      assert_equal 100.0, json["limit"]["amount"].to_f
      assert_equal "2026-06", json["limit"]["from"]
    end
  end

  test "cap is null for income operations and 422 on bad params, 401 without auth" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Spesa A", spending_roof: 100)
      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "+"), headers: @headers, as: :json
      assert_nil JSON.parse(response.body)["cap"]

      get spending_limit_status_operations_path(type_id: t.id, date: "bad", amount: 50, sign: "-"), headers: @headers, as: :json
      assert_response :unprocessable_content

      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "-"), as: :json
      assert_response :unauthorized
    end
  end

  test "categorized transfers count toward the limits by cash direction" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Investimenti", spending_roof: 100)
      invest = Account.create!(name: "Broker", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 1000)
      bank = accounts(:one)
      cash = accounts(:cash)
      # versamento to the broker with the category: cost direction, counts
      Movement.create!(from_account: bank, to_account: invest, type: t, user: @user, amount: 60, date: Date.new(2026, 6, 3))
      # internal giroconto with the same category: never counts
      Movement.create!(from_account: bank, to_account: cash, type: t, user: @user, amount: 999, date: Date.new(2026, 6, 4))
      # prelievo from the broker: income direction, does not add to the cost total
      Movement.create!(from_account: invest, to_account: bank, type: t, user: @user, amount: 30, date: Date.new(2026, 6, 5))

      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "-"), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      # net signed total: 60 cost - 30 refund + 50 new amount;
      # the internal giroconto never counts
      assert_equal 80.0, json["total_month"].to_f
      assert_nil json["cap"] # roof 100 > 80 net (the gross total 110 would cap)

      # the savings card nets the category spending: 60 versamento - 30 prelievo,
      # the internal giroconto never counts
      get period_summary_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_response :success
      row = JSON.parse(response.body)["savings"]["rows"].find { |r| r["type_id"] == t.id }
      assert_equal 100.0, row["limit"].to_f
      assert_equal 30.0, row["spent"].to_f
    end
  end

  test "transfer sides decide the direction: investment bound is a cost, internal is not" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Investimenti", spending_roof: 100)
      broker = Account.create!(name: "Broker", kind: "investment", opening_date: Date.new(2020, 1, 1), opening_balance: 0)
      bank = accounts(:one)
      cash = accounts(:cash)

      # toward the broker: invested direction, the amount counts and the roof cap scats
      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 150, sign: "-",
                                                from_account_id: bank.id, to_account_id: broker.id), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal "invested", json["direction"]
      assert_equal 150.0, json["total_month"].to_f
      assert_equal 0, json["cap"]

      # internal giroconto: no cap and the amount does not inflate the totals
      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 150, sign: "-",
                                                from_account_id: bank.id, to_account_id: cash.id), headers: @headers, as: :json
      json = JSON.parse(response.body)
      assert_equal "internal", json["direction"]
      assert_nil json["cap"]
      assert_equal 0.0, json["total_month"].to_f

      # sign-only calls keep the old behavior and carry the direction too
      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "+"), headers: @headers, as: :json
      assert_equal "income", JSON.parse(response.body)["direction"]
    end
  end

  test "refunds subtract from the net totals and never trigger the cap" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t = Type.create!(name: "Spesa A", spending_roof: 100)
      bank = accounts(:one)
      Movement.create!(from_account: bank, to_account: nil, type: t, user: @user, amount: 100, date: Date.new(2026, 6, 3))
      Movement.create!(from_account: nil, to_account: bank, type: t, user: @user, amount: 30, date: Date.new(2026, 6, 4))

      # 100 cost - 30 refund + 20 new cost = 90 net: under the roof, while the
      # gross total (120) would cap
      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 20, sign: "-"), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal 90.0, json["total_month"].to_f
      assert_nil json["cap"]

      # a would-be refund subtracts too and never caps
      get spending_limit_status_operations_path(type_id: t.id, date: "2026-06-12", amount: 50, sign: "+"), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)
      assert_equal "income", json["direction"]
      assert_equal 20.0, json["total_month"].to_f # 100 - 30 - 50
      assert_nil json["cap"]
    end
  end
end
