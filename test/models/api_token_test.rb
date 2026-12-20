require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
  end

  test "create_with_token! returns the plain token once and stores only the digest" do
    record, token = ApiToken.create_with_token!(@user, name: "Claude Code")
    assert token.present?
    assert_not_equal token, record.token_digest
    assert_equal Digest::SHA256.hexdigest(token), record.token_digest
    assert_equal "Claude Code", record.name
    assert_equal @user.id, record.user_id
  end

  test "authenticate_by_token finds the active token and rejects unknown ones" do
    record, token = ApiToken.create_with_token!(@user, name: "t")
    assert_equal record, ApiToken.authenticate_by_token(token)
    assert_nil ApiToken.authenticate_by_token("wrong-token")
  end

  test "revoked tokens no longer authenticate and leave the active scope" do
    record, token = ApiToken.create_with_token!(@user, name: "t")
    record.revoke!
    assert record.revoked?
    assert_nil ApiToken.authenticate_by_token(token)
    assert_not_includes ApiToken.active, record
  end

  test "digests are unique" do
    ApiToken.create_with_token!(@user, name: "a")
    assert_raises(ActiveRecord::RecordInvalid) do
      ApiToken.create!(user: @user, name: "b", token_digest: ApiToken.first.token_digest)
    end
  end

  test "default scopes are read-only, writing is opt-in" do
    record, = ApiToken.create_with_token!(@user, name: "t")
    assert_equal %w[types:read users:read operations:read], record.scopes
    assert record.allows?("operations:read")
    assert_not record.allows?("operations:create")
  end

  test "custom scopes are stored and checked" do
    record, = ApiToken.create_with_token!(@user, name: "t", scopes: ["operations:create", "types:read"])
    assert_equal ["operations:create", "types:read"], record.scopes
    assert record.allows?("types:read")
    assert_not record.allows?("operations:read")
  end

  test "unknown scopes are rejected" do
    assert_raises(ActiveRecord::RecordInvalid) do
      ApiToken.create_with_token!(@user, name: "t", scopes: ["admin:all"])
    end
    assert_raises(ActiveRecord::RecordInvalid) do
      ApiToken.create_with_token!(@user, name: "t2", scopes: ["withdrawals:read"])
    end
  end

  test "transfers scopes are known, transfers:destroy is not" do
    record, = ApiToken.create_with_token!(@user, name: "t", scopes: %w[transfers:read transfers:create transfers:update])
    assert record.allows?("transfers:read")
    assert record.allows?("transfers:create")
    assert record.allows?("transfers:update")
    assert_not record.allows?("transfers:destroy")

    assert_raises(ActiveRecord::RecordInvalid) do
      ApiToken.create_with_token!(@user, name: "t2", scopes: ["transfers:destroy"])
    end
  end

  test "SCOPES contains no destroy scope for any resource" do
    assert_empty ApiToken::SCOPES.grep(/destroy/)
  end
end

class ApiTokenExpiryTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
  end

  test "token stops authenticating after expires_at" do
    _, token = ApiToken.create_with_token!(@user, name: "t", expires_at: 1.day.from_now)
    assert ApiToken.authenticate_by_token(token)
    travel_to 2.days.from_now do
      assert_nil ApiToken.authenticate_by_token(token)
    end
  end

  test "token without expires_at never expires" do
    _, token = ApiToken.create_with_token!(@user, name: "t")
    travel_to 10.years.from_now do
      assert ApiToken.authenticate_by_token(token)
    end
  end

  test "create_with_token! rejects a past expires_at" do
    assert_raises(ActiveRecord::RecordInvalid) do
      ApiToken.create_with_token!(@user, name: "t", expires_at: 1.day.ago)
    end
  end

  test "expired? reflects expires_at" do
    record, = ApiToken.create_with_token!(@user, name: "t", expires_at: 1.day.from_now)
    assert_not record.expired?
    travel_to 2.days.from_now do
      assert record.expired?
    end
  end
end
