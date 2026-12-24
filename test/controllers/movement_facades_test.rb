require "test_helper"

# The two facades share the movements table: each must never reach the rows
# of the other kind. In the test environment RecordNotFound propagates
# (show_exceptions = :none); in production Rails maps it to a 404.
class MovementFacadesTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Movement.delete_all
    @from = accounts(:one)
    @to = accounts(:two)
    @operation = Movement.create!(from_account: @from, to_account: nil, type: types(:one), user: @user,
                                  amount: 10, date: Date.new(2026, 3, 15))
    @transfer = Movement.create!(from_account: @from, to_account: @to, user: @user,
                                 amount: 20, date: Date.new(2026, 3, 16))
  end

  test "the operations facade never reaches transfer-kind rows" do
    assert_raises(ActiveRecord::RecordNotFound) { get "/operations/#{@transfer.id}.json", headers: @headers, as: :json }
    assert_raises(ActiveRecord::RecordNotFound) do
      patch "/operations/#{@transfer.id}.json", params: { operation: { amount: 99 } }, headers: @headers, as: :json
    end
    assert_raises(ActiveRecord::RecordNotFound) { delete "/operations/#{@transfer.id}.json", headers: @headers, as: :json }
    assert_equal 20.0, @transfer.reload.amount.to_f
  end

  test "the transfers facade never reaches operation-kind rows" do
    assert_raises(ActiveRecord::RecordNotFound) { get "/transfers/#{@operation.id}.json", headers: @headers, as: :json }
    assert_raises(ActiveRecord::RecordNotFound) do
      patch "/transfers/#{@operation.id}.json", params: { transfer: { amount: 99 } }, headers: @headers, as: :json
    end
    assert_raises(ActiveRecord::RecordNotFound) { delete "/transfers/#{@operation.id}.json", headers: @headers, as: :json }
    assert_equal 10.0, @operation.reload.amount.to_f
  end

  test "unknown ids raise RecordNotFound on both facades" do
    assert_raises(ActiveRecord::RecordNotFound) { get "/operations/999999.json", headers: @headers, as: :json }
    assert_raises(ActiveRecord::RecordNotFound) { get "/transfers/999999.json", headers: @headers, as: :json }
  end
end
