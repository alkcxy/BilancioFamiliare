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
end
