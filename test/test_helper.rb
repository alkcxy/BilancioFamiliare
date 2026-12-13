ENV["RAILS_ENV"] ||= "test"
require File.expand_path("../config/environment", __dir__)
require "rails/test_help"
require "minitest/mock"

module ActiveSupport
  class TestCase
    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    setup { Rails.cache.clear }

    setup { Rails.cache.clear }

    def auth_headers(user)
      token = JWT.encode({ user: { id: user.id, name: user.name, email: user.email } }, Rails.application.config.bilancio[:token_key_base], "HS512")
      { authorization: "Bearer #{token}" }
    end

    def with_env(vars)
      original = vars.keys.to_h { |k| [k, ENV[k]] }
      vars.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
      yield
    ensure
      original.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    end
  end
end
