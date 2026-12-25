require "test_helper"

class OperationsChartDataTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "chart_data returns per-year, per-month and per-day aggregates plus saldo_today" do
    travel_to Date.new(2026, 6, 15) do
      Movement.delete_all
      t_a = Type.create!(name: "Spesa A")
      t_in = Type.create!(name: "Stipendio")
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 100, date: Date.new(2025, 3, 10))
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 300, date: Date.new(2026, 6, 10))
      Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 200, date: Date.new(2026, 6, 12))
      Movement.create!(from_account: nil, to_account: accounts(:one), type: t_in, user: @user, amount: 1000, date: Date.new(2026, 6, 1))
      Movement.create!(from_account: nil, to_account: accounts(:one), type: t_in, user: @user, amount: 900, date: Date.new(2026, 6, 20)) # future: not in saldo_today

      get chart_data_operations_path(years: "2025,2026"), headers: @headers, as: :json
      assert_response :success
      json = JSON.parse(response.body)

      per_year = json["per_year"]
      assert_equal %w[2025 2026], per_year["labels"]
      uscite = per_year["datasets"].find { |d| d["label"] == "Uscite" }
      assert_equal([100.0, 500.0], uscite["data"].map(&:to_f))
      entrate = per_year["datasets"].find { |d| d["label"] == "Entrate" }
      assert_equal([0.0, 1900.0], entrate["data"].map(&:to_f))

      per_month = json["per_month_by_sign"].find { |c| c["cat"] == "Uscite" }
      y2026 = per_month["by_year"].find { |y| y["year"] == "2026" }
      ds = y2026["data"]["datasets"].find { |d| d["label"] == "Spesa A" }
      assert_equal 500.0, ds["data"][5].to_f # june
      assert_equal 0.0, ds["data"][0].to_f # january

      per_day = json["per_day_by_sign"].find { |c| c["cat"] == "Uscite" }
      ds = per_day["data"]["datasets"][0]
      assert_includes per_day["data"]["labels"], "Spesa A"
      # Spesa A: min date 2025-03-10, max 2026-06-12; minD = 2025-01-01; days = (2026-06-12 - 2025-01-01) + 1 = 528
      days = (Date.new(2026, 6, 12) - Date.new(2025, 1, 1)).to_i + 1
      assert_equal (600.0 / days).round(2), ds["data"][0].to_f

      # saldo today (before 2026-06-15): -100 (2025) - 500 (june) + 1000 (june 1) = 400
      assert_equal 400.0, json["saldo_today"].to_f
    end
  end

  test "chart_data returns 422 without years and 401 without auth" do
    get chart_data_operations_path, headers: @headers, as: :json
    assert_response :unprocessable_content
    get chart_data_operations_path(years: "2026"), as: :json
    assert_response :unauthorized
  end

  test "chart_data per_month_by_sign datasets carry a distinct background_color per type from CHART_COLORS" do
    Movement.delete_all
    t_a = Type.create!(name: "Spesa A")
    t_b = Type.create!(name: "Spesa B")
    t_in = Type.create!(name: "Stipendio")
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 100, date: Date.new(2025, 3, 10))
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 200, date: Date.new(2026, 6, 10))
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_b, user: @user, amount: 50, date: Date.new(2026, 6, 11))
    Movement.create!(from_account: nil, to_account: accounts(:one), type: t_in, user: @user, amount: 1000, date: Date.new(2026, 6, 1))

    get chart_data_operations_path(years: "2025,2026"), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)

    per_month = json["per_month_by_sign"].find { |c| c["cat"] == "Uscite" }
    y2026 = per_month["by_year"].find { |y| y["year"] == "2026" }
    y2025 = per_month["by_year"].find { |y| y["year"] == "2025" }
    ds2026 = y2026["data"]["datasets"]
    ds2025 = y2025["data"]["datasets"]

    colors = ds2026.map { |d| d["background_color"] }
    assert_equal 2, colors.size
    assert_equal colors.uniq, colors, "expected a distinct background_color per type"
    colors.each { |c| assert_includes Movement::CHART_COLORS, c }

    a2026 = ds2026.find { |d| d["label"] == "Spesa A" }
    a2025 = ds2025.find { |d| d["label"] == "Spesa A" }
    assert_equal a2025["background_color"], a2026["background_color"], "the same type must keep the same color across years"

    entrate = json["per_month_by_sign"].find { |c| c["cat"] == "Entrate" }
    in_year = entrate["by_year"].find { |y| y["year"] == "2026" }
    in_ds = in_year["data"]["datasets"]
    assert_equal 1, in_ds.size
    assert_includes Movement::CHART_COLORS, in_ds[0]["background_color"]
  end

  test "chart_data applies the type_ids filter to the monthly datasets" do
    Movement.delete_all
    t_a = Type.create!(name: "Spesa A")
    t_b = Type.create!(name: "Spesa B")
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 100, date: Date.new(2026, 6, 10))
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_b, user: @user, amount: 50, date: Date.new(2026, 6, 11))

    get chart_data_operations_path(years: "2026", type_ids: t_b.id.to_s), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)

    per_month = json["per_month_by_sign"].find { |c| c["cat"] == "Uscite" }
    labels = per_month["by_year"].flat_map { |y| y["data"]["datasets"].map { |d| d["label"] } }
    assert_equal ["Spesa B"], labels

    uscite = json["per_year"]["datasets"].find { |d| d["label"] == "Uscite" }
    assert_equal [50.0], uscite["data"].map(&:to_f)
  end

  test "chart_data with uncategorized includes null-category rows under Senza categoria" do
    Movement.delete_all
    t_a = Type.create!(name: "Spesa A")
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 100, date: Date.new(2026, 6, 10))
    Movement.create!(from_account: accounts(:one), to_account: nil, user: @user, amount: 40, date: Date.new(2026, 6, 11))
    Movement.create!(from_account: nil, to_account: accounts(:one), user: @user, amount: 25, date: Date.new(2026, 6, 12))

    # without the flag the uncategorized rows stay out (current default)
    get chart_data_operations_path(years: "2026"), headers: @headers, as: :json
    json = JSON.parse(response.body)
    uscite = json["per_year"]["datasets"].find { |d| d["label"] == "Uscite" }
    assert_equal [100.0], uscite["data"].map(&:to_f)

    # with the flag alone only the uncategorized rows are selected, like the
    # table does with the sentinel filter alone
    get chart_data_operations_path(years: "2026", uncategorized: 1), headers: @headers, as: :json
    json = JSON.parse(response.body)
    uscite = json["per_year"]["datasets"].find { |d| d["label"] == "Uscite" }
    entrate = json["per_year"]["datasets"].find { |d| d["label"] == "Entrate" }
    assert_equal [40.0], uscite["data"].map(&:to_f)
    assert_equal [25.0], entrate["data"].map(&:to_f)
    per_day = json["per_day_by_sign"].find { |c| c["cat"] == "Uscite" }
    assert_includes per_day["data"]["labels"], "Senza categoria"
    assert_not_includes per_day["data"]["labels"], "Spesa A"
  end

  test "chart_data combines type_ids with the uncategorized flag" do
    Movement.delete_all
    t_a = Type.create!(name: "Spesa A")
    t_b = Type.create!(name: "Spesa B")
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_a, user: @user, amount: 100, date: Date.new(2026, 6, 10))
    Movement.create!(from_account: accounts(:one), to_account: nil, type: t_b, user: @user, amount: 70, date: Date.new(2026, 6, 10))
    Movement.create!(from_account: accounts(:one), to_account: nil, user: @user, amount: 40, date: Date.new(2026, 6, 11))

    get chart_data_operations_path(years: "2026", type_ids: t_a.id, uncategorized: 1), headers: @headers, as: :json
    json = JSON.parse(response.body)
    uscite = json["per_year"]["datasets"].find { |d| d["label"] == "Uscite" }
    assert_equal [140.0], uscite["data"].map(&:to_f) # Spesa A 100 + uncategorized 40, Spesa B excluded
    per_day = json["per_day_by_sign"].find { |c| c["cat"] == "Uscite" }
    assert_includes per_day["data"]["labels"], "Spesa A"
    assert_includes per_day["data"]["labels"], "Senza categoria"
    assert_not_includes per_day["data"]["labels"], "Spesa B"
  end
end
