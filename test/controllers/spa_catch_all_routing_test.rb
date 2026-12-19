require 'test_helper'

# Pure routing assertions for the SPA catch-all: no controller action runs and
# nothing is rendered, so no Vite manifest is needed and these tests run in CI.
class SpaCatchAllRoutingTest < ActionDispatch::IntegrationTest
  def recognize(path, method: :get, accept: 'text/html')
    env = Rack::MockRequest.env_for(path, method: method.to_s.upcase)
    env['HTTP_ACCEPT'] = accept if accept
    request = ActionDispatch::Request.new(env)
    Rails.application.routes.recognize_path_with_request(request, path, {})
  rescue ActionController::RoutingError
    nil
  end

  test "clean SPA paths with HTML accept route to vue#index" do
    {
      '/operations/123' => 'operations/123',
      '/operations/new' => 'operations/new',
      '/operations/2024/03' => 'operations/2024/03',
      '/types/5/edit' => 'types/5/edit',
      '/users' => 'users',
      '/legacy-page' => 'legacy-page',
      '/login' => 'login',
    }.each do |path, glob|
      params = recognize(path)
      assert_equal({ controller: 'vue', action: 'index', path: glob },
                   params&.slice(:controller, :action, :path), "#{path} should route to the SPA")
    end
  end

  test "withdrawal API paths are no longer routed" do
    assert_nil recognize('/withdrawals.json')
    assert_nil recognize('/withdrawals/1.json')
    assert_nil recognize('/withdrawals/all.json')
    assert_nil recognize('/withdrawals/archive.json')
    assert_nil recognize('/withdrawals/income_candidates.json')
    assert_nil recognize('/withdrawals.json', method: :post)
  end

  test "json API paths route to the API controller even with HTML accept" do
    params = recognize('/operations/123.json', accept: 'text/html')
    assert_equal 'operations', params[:controller]
    assert_equal 'show', params[:action]
    assert_equal '123', params[:id]
    assert_equal 'json', params[:format]

    params = recognize('/operations.json', accept: 'text/html')
    assert_equal 'operations', params[:controller]
    assert_equal 'index', params[:action]
  end

  test "uppercase .JSON paths are also excluded from the catch-all" do
    params = recognize('/operations/123.JSON', accept: 'text/html')
    assert_equal 'operations', params[:controller]
    assert_equal 'show', params[:action]
  end

  test "non-HTML accept on an unknown path does not match the catch-all" do
    assert_nil recognize('/no-such-api-path', accept: 'application/json')
    assert_nil recognize('/no-such-api-path', accept: 'application/xml')
  end

  test "mixed accept with json first does not match the catch-all" do
    assert_nil recognize('/no-such-api-path', accept: 'application/json, text/html')
  end

  # Rails falls back to html when the only listed type has q=0, so the catch-all still matches
  test "zero-q html accept still matches the catch-all due to the Rails format fallback" do
    assert_not_nil recognize('/no-such-api-path', accept: 'text/html;q=0')
  end

  test "cable path is not routed to the SPA" do
    params = recognize('/cable')
    assert params.nil? || params[:controller] != 'vue'
  end

  test "POST to an unknown path does not match the GET-only catch-all" do
    assert_nil recognize('/no-such-route', method: :post)
  end

  test "login POST and auth sso stay on their own routes" do
    params = recognize('/login', method: :post)
    assert_equal({ controller: 'sessions', action: 'create' }, params.slice(:controller, :action))

    params = recognize('/auth/sso')
    assert_equal({ controller: 'sso', action: 'show' }, params.slice(:controller, :action))
  end
end
