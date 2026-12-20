require "test_helper"

class OperationsChartDataPerDayTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Operation.delete_all
    @t_a = Type.create!(name: "Spesa A")
    @t_in = Type.create!(name: "Stipendio")
    Operation.create!(sign: "-", amount: 100, type_id: @t_a.id, user_id: @user.id, account_id: accounts(:one).id, date: Date.new(2026, 3, 3))
    Operation.create!(sign: "-", amount: 50, type_id: @t_a.id, user_id: @user.id, account_id: accounts(:one).id, date: Date.new(2026, 3, 3))
    Operation.create!(sign: "-", amount: 70, type_id: @t_a.id, user_id: @user.id, account_id: accounts(:one).id, date: Date.new(2026, 3, 31))
    Operation.create!(sign: "+", amount: 1000, type_id: @t_in.id, user_id: @user.id, account_id: accounts(:one).id, date: Date.new(2026, 3, 1))
    # same day but another month: must not leak into March
    Operation.create!(sign: "-", amount: 999, type_id: @t_a.id, user_id: @user.id, account_id: accounts(:one).id, date: Date.new(2026, 4, 3))
  end

  test "chart_data with month returns the per-calendar-day totals for that month" do
    get chart_data_operations_path(years: "2026", month: 3), headers: @headers, as: :json
    assert_response :success
    per_day = response.parsed_body["per_day"]
    assert_equal 31, per_day["labels"].length
    assert_equal "1", per_day["labels"].first
    assert_equal "31", per_day["labels"].last
    uscite = per_day["datasets"].find { |d| d["label"] == "Uscite" }
    entrate = per_day["datasets"].find { |d| d["label"] == "Entrate" }
    assert_equal 150.0, uscite["data"][2] # 2026-03-03: 100 + 50
    assert_equal 70.0, uscite["data"][30] # 2026-03-31
    assert_equal 0.0, uscite["data"][0]
    assert_equal 1000.0, entrate["data"][0] # 2026-03-01
    assert_equal "#FF6384", uscite["background_color"]
    assert_equal "#36A2EB", entrate["background_color"]
  end

  test "chart_data with month honors type_ids" do
    get chart_data_operations_path(years: "2026", month: 3, type_ids: [@t_in.id].join(",")), headers: @headers, as: :json
    assert_response :success
    per_day = response.parsed_body["per_day"]
    assert_equal(["Entrate"], per_day["datasets"].map { |d| d["label"] })
    assert_equal 1000.0, per_day["datasets"][0]["data"][0]
    assert_equal 0.0, per_day["datasets"][0]["data"][2]
  end

  test "chart_data without month returns per_day null" do
    get chart_data_operations_path(years: "2026"), headers: @headers, as: :json
    assert_response :success
    assert_nil response.parsed_body["per_day"]
  end

  test "chart_data with an invalid month returns per_day null" do
    get chart_data_operations_path(years: "2026", month: 13), headers: @headers, as: :json
    assert_response :success
    assert_nil response.parsed_body["per_day"]
  end
end
