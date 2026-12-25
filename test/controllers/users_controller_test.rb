require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "should get index" do
    get users_path, headers: @headers, as: :json
    assert_response :success
  end

  test "index paginates with 30 per page by default and exposes total" do
    35.times { |i| User.create!(name: "User #{i}", email: "user#{i}@example.com", password: "password123") }
    get users_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json["page"]
    assert_equal 30, json["per_page"]
    assert_equal 30, json["users"].size
    assert_equal User.count, json["total"]

    get users_path(page: 2), headers: @headers, as: :json
    json2 = JSON.parse(response.body)
    assert_equal 2, json2["page"]
    assert_equal json["total"] - 30, json2["users"].size
  end

  test "should get new" do
    get new_user_path, headers: @headers, as: :json
    assert_response :success
  end

  test "should create user" do
    assert_difference("User.count") do
      post users_path, params: { user: { blocked: @user.blocked, email: "ciccio@ciccio.it", name: @user.name, password: "password123", password_confirmation: "password123" } }, headers: @headers, as: :json
    end

    assert_response :created
  end

  test "should show user" do
    get user_path(id: @user.id), headers: @headers, as: :json
    assert_response :success
  end

  test "should get edit" do
    get edit_user_path(id: @user.id), headers: @headers, as: :json
    assert_response :success
  end

  test "should update user" do
    patch user_path(id: @user.id), params: { user: { blocked: @user.blocked, email: @user.email, name: @user.name, password_digest: @user.password_digest } }, headers: @headers, as: :json
    assert_response :success
  end

  test "should destroy user" do
    assert_raises do
      delete user_path(id: @user.id), headers: @headers, as: :json
    end
  end

  test "create is allowed without auth token only when no users exist (bootstrap)" do
    Movement.delete_all
    User.delete_all
    assert_difference("User.count", 1) do
      post users_path, params: { user: { name: "First", email: "first@first.it", password: "password123", password_confirmation: "password123" } }, as: :json
    end
    assert_response :created
  end

  test "create returns 401 without auth token when a user already exists" do
    assert_no_difference("User.count") do
      post users_path, params: { user: { name: "Anon", email: "anon@anon.it", password: "password123", password_confirmation: "password123" } }, as: :json
    end
    assert_response :unauthorized
  end

  test "index returns 200 with empty list when no users exist (anonymous bootstrap allowed)" do
    Movement.delete_all
    User.delete_all
    get users_path, as: :json
    assert_response :success
    assert_equal [], JSON.parse(response.body)["users"]
  end

  test "should return 401 without auth token" do
    get users_path, as: :json
    assert_response :unauthorized
  end

  test "create with invalid params returns unprocessable entity" do
    post users_path, params: { user: { name: nil, email: nil, password: "x" } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "update with invalid params returns unprocessable entity" do
    patch user_path(id: @user.id), params: { user: { name: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "show response contains expected fields" do
    get user_path(id: @user.id), headers: @headers, as: :json
    json = JSON.parse(response.body)
    %w[id name email blocked url].each { |f| assert json.key?(f), "missing field: #{f}" }
  end
end
