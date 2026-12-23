require "test_helper"

class VueControllerTest < ActionDispatch::IntegrationTest
  setup { skip "requires vite build" if ENV["CI"] }

  test "root path returns success" do
    get root_path
    assert_response :success
  end

  test "root path renders vue mount point" do
    get root_path
    assert_match 'id="app"', response.body
  end

  test "root path includes vite script tag" do
    get root_path
    assert_match 'type="module"', response.body
  end

  # Clean SPA URLs (no .json, HTML accept) must serve the Vue app, not hit API controllers
  test "clean SPA paths render the vue mount point" do
    %w[/operations/123 /operations/new /operations/import /operations/2024/03
       /operations/year/2024 /types/5/edit /users/new /legacy-page /login].each do |path|
      get path, headers: { "Accept" => "text/html,application/xhtml+xml" }
      assert_response :success, "#{path} should serve the SPA"
      assert_match 'id="app"', response.body
    end
  end

  test "json API routes are not swallowed by the SPA catch-all" do
    get "/operations.json"
    assert_response :unauthorized
    assert_equal "application/json", response.media_type

    movement = Movement.create!(from_account: accounts(:one), type: types(:one), user: users(:one), amount: 10, date: Date.new(2026, 3, 15))
    get "/operations/#{movement.id}.json"
    assert_response :unauthorized
    assert_equal "application/json", response.media_type

    get "/types.json"
    assert_response :unauthorized

    # even a browser-like Accept must not let the catch-all swallow .json API calls
    get "/operations.json", headers: { "Accept" => "text/html" }
    assert_response :unauthorized
    assert_equal "application/json", response.media_type
  end

  test "action cable path is not captured by the SPA catch-all" do
    get "/cable"
    refute_match 'id="app"', response.body
  end

  test "catch-all does not match non-HTML GET requests" do
    assert_raises(ActionController::RoutingError) do
      get "/no-such-api-path", headers: { "Accept" => "application/json" }
    end
  end

  test "non-GET request to an unknown path is not captured by the catch-all" do
    assert_raises(ActionController::RoutingError) { post "/no-such-route" }
  end
end
