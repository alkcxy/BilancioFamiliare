require "test_helper"

class TypesControllerTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper

  setup do
    @type = types(:one)
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "types table exposes the disabled and income columns the create/update params rely on" do
    assert_includes Type.column_names, "disabled"
    assert_includes Type.column_names, "income"
  end

  test "should get index" do
    get types_path, headers: @headers, as: :json
    assert_response :success
  end

  test "index paginates with 30 per page by default and exposes total" do
    35.times { |i| Type.create!(name: "Categoria #{i}") }
    get types_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json["page"]
    assert_equal 30, json["per_page"]
    assert_equal 30, json["types"].size
    assert_equal Type.count, json["total"]

    get types_path(page: 2), headers: @headers, as: :json
    json2 = JSON.parse(response.body)
    assert_equal 2, json2["page"]
    assert_equal json["total"] - 30, json2["types"].size
  end

  test "should get new" do
    get new_type_path, headers: @headers, as: :json
    assert_response :success
  end

  test "should create type" do
    assert_difference("Type.count") do
      post types_path, params: { type: { description: @type.description, name: @type.name } }, headers: @headers, as: :json
    end

    assert_response :created
  end

  test "should show type" do
    get type_path(id: @type.id), headers: @headers, as: :json
    assert_response :success
  end

  test "should get edit" do
    get edit_type_path(id: @type.id), headers: @headers, as: :json
    assert_response :success
  end

  test "should update type" do
    patch type_path(id: @type.id), params: { type: { description: @type.description, name: @type.name } }, headers: @headers, as: :json
    assert_response :success
  end

  test "should destroy type" do
    assert_difference("Type.count", -1) do
      delete type_path(id: @type.id), headers: @headers, as: :json
    end

    assert_response :no_content
  end

  test "should return 401 without auth token" do
    get types_path, as: :json
    assert_response :unauthorized
  end

  test "create with invalid params returns unprocessable entity" do
    post types_path, params: { type: { name: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "update with invalid params returns unprocessable entity" do
    patch type_path(id: @type.id), params: { type: { name: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "update keeps valid dated entries and legacy non-numeric spending_limit keys" do
    patch type_path(id: @type.id), params: {
      type: { name: @type.name, spending_limit: { "1" => { year: 2026, month: 1, amount: 100 }, "note" => "keep me" } }
    }, headers: @headers, as: :json
    assert_response :success
    limit = @type.reload.spending_limit
    assert_equal 100, limit["1"]["amount"]
    assert_equal "keep me", limit["note"]
  end

  test "update drops malformed dated spending_limit entries" do
    patch type_path(id: @type.id), params: {
      type: { name: @type.name, spending_limit: { "1" => { year: 2026, month: 13, amount: 100 }, "2" => { year: 2026, month: 2, amount: 50 } } }
    }, headers: @headers, as: :json
    assert_response :success
    limit = @type.reload.spending_limit
    assert_nil limit["1"]
    assert_equal 50, limit["2"]["amount"]
  end

  test "update with empty spending_limit object clears the column" do
    @type.update!(spending_limit: { "1" => { year: 2026, month: 1, amount: 100 } })
    patch type_path(id: @type.id), params: { type: { name: @type.name, spending_limit: {} } }, headers: @headers, as: :json
    assert_response :success
    assert_equal({}, @type.reload.spending_limit)
  end

  test "update without spending_limit key leaves the column unchanged" do
    @type.update!(spending_limit: { "1" => { year: 2026, month: 1, amount: 100 } })
    patch type_path(id: @type.id), params: { type: { name: @type.name } }, headers: @headers, as: :json
    assert_response :success
    assert_equal 100, @type.reload.spending_limit["1"]["amount"]
  end

  test "show response contains expected fields" do
    get type_path(id: @type.id), headers: @headers, as: :json
    json = JSON.parse(response.body)
    %w[id name url].each { |f| assert json.key?(f), "missing field: #{f}" }
  end

  test "update broadcasts to operations channel" do
    Movement.create!(from_account: accounts(:one), type: @type, user: @user, amount: 10, date: Date.new(2016, 3, 15))
    Movement.create!(from_account: accounts(:one), type: @type, user: @user, amount: 10, date: Date.new(2017, 3, 15))
    # one broadcast per distinct year of the type's operation-kind movements
    expected = Movement.operations.where(type_id: @type.id).select(:year).distinct.count
    assert_broadcasts("operations", expected) do
      patch type_path(id: @type.id), params: { type: { name: @type.name, description: @type.description } }, headers: @headers, as: :json
    end
  end

  test "destroy broadcasts to operations channel" do
    # an operation-kind movement (deleted with the type) and a categorized
    # transfer (survives with type_id nullified, refetched on the cache stamp)
    operation = Movement.create!(from_account: accounts(:one), type: @type, user: @user, amount: 10, date: Date.new(2016, 3, 15))
    transfer = Movement.create!(from_account: accounts(:one), to_account: accounts(:two), type: @type, user: @user, amount: 10, date: Date.new(2017, 3, 15))
    assert_broadcasts("operations", 1) do
      delete type_path(id: @type.id), headers: @headers, as: :json
    end
    assert_response :no_content
    # DB side effects: the operation-kind movement is deleted, the categorized
    # transfer survives without the category
    assert_not Movement.exists?(operation.id)
    assert transfer.reload.type_id.nil?
    assert_not Type.exists?(@type.id)
  end

  test "type JSON exposes disabled and income flags" do
    @type.update!(disabled: true, income: true)
    get type_path(id: @type.id), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal true, json["disabled"]
    assert_equal true, json["income"]
  end

  test "update persists disabled and income flags via HTTP params" do
    patch type_path(id: @type.id), params: { type: { name: @type.name, disabled: true, income: true } }, headers: @headers, as: :json
    assert_response :success
    @type.reload
    assert_equal true, @type.disabled
    assert_equal true, @type.income
  end

  test "create works with and without the disabled flag" do
    assert_difference("Type.count") do
      post types_path, params: { type: { name: "Senza flag" } }, headers: @headers, as: :json
    end
    assert_response :success
    assert_equal false, Type.order(:id).last.disabled

    assert_difference("Type.count") do
      post types_path, params: { type: { name: "Con flag", disabled: true } }, headers: @headers, as: :json
    end
    assert_response :success
    assert_equal true, Type.order(:id).last.disabled
  end

  test "index with q filters by name" do
    Type.create!(name: "ZZQAlimentari")
    Type.create!(name: "ZZQBolle")
    get types_path(q: "ZZQAlim"), headers: @headers, as: :json
    assert_response :success
    names = JSON.parse(response.body)["types"].map { |t| t["name"] }
    assert_includes names, "ZZQAlimentari"
    assert_not_includes names, "ZZQBolle"
  end

  test "index with q filters by description" do
    Type.create!(name: "ZZQNomeA", description: "spesa quotidianazzq")
    Type.create!(name: "ZZQNomeB", description: "altra cosa")
    get types_path(q: "quotidianazzq"), headers: @headers, as: :json
    assert_response :success
    names = JSON.parse(response.body)["types"].map { |t| t["name"] }
    assert_includes names, "ZZQNomeA"
    assert_not_includes names, "ZZQNomeB"
  end

  test "index with q matching nothing returns an empty list" do
    get types_path(q: "ZZQNessunMatchPossibile"), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 0, json["total"]
    assert_equal [], json["types"]
  end

  test "index with empty q returns the full list" do
    get types_path(q: ""), headers: @headers, as: :json
    assert_response :success
    assert_equal Type.count, JSON.parse(response.body)["total"]
  end

  test "index with q paginates the filtered results" do
    35.times { |i| Type.create!(name: "ZZQPag #{i}") }
    get types_path(q: "ZZQPag", page: 1), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 35, json["total"]
    assert_equal 30, json["types"].size

    get types_path(q: "ZZQPag", page: 2), headers: @headers, as: :json
    assert_response :success
    json2 = JSON.parse(response.body)
    assert_equal 2, json2["page"]
    assert_equal 35, json2["total"]
    assert_equal 5, json2["types"].size
  end

  test "index with q shows the same shared data to every authenticated user" do
    Type.create!(name: "ZZQCondivisa")
    get types_path(q: "ZZQCondivisa"), headers: auth_headers(users(:two)), as: :json
    assert_response :success
    names = JSON.parse(response.body)["types"].map { |t| t["name"] }
    assert_includes names, "ZZQCondivisa"
  end

  test "index with q treats % and _ as literal characters" do
    Type.create!(name: "Sconto 100% reale")
    Type.create!(name: "100 euro buoni")
    get types_path(q: "100%"), headers: @headers, as: :json
    assert_response :success
    names = JSON.parse(response.body)["types"].map { |t| t["name"] }
    assert_includes names, "Sconto 100% reale"
    assert_not_includes names, "100 euro buoni"
  end
end
