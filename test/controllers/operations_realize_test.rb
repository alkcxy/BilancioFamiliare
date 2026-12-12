require 'test_helper'

class OperationsRealizeTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @headers = auth_headers(@user)
    Operation.delete_all
    RecurrenceRule.delete_all
    @type = Type.create!(name: 'Affitto')
    @master = Operation.create!(sign: '-', amount: 800, type_id: @type.id, user_id: @user.id, account_id: accounts(:one).id, date: Date.new(2026, 1, 1))
    # create the rule directly so no occurrence auto-materializes in setup
    @master.create_recurrence_rule!(rule: {
      'interval' => 1, 'type' => 3, 'week' => nil, 'wday' => nil, 'day_of_month' => 1, 'last_date' => nil
    }, active: true)
  end

  test "GET calendar auto-materializes due occurrences of active rules as real operations" do
    travel_to Date.new(2026, 6, 15) do
      get calendar_month_operations_path(year: 2026, month: 5), headers: @headers, as: :json
      assert_response :success
      rows = JSON.parse(response.body)
      realized = rows.select { |o| o['source_operation_id'] == @master.id }
      assert_equal %w[2026-05-01], realized.map { |o| o['date'] }.sort
      assert_empty rows.select { |o| o['planned'] == true }
      # june got its due occurrence too, idempotently
      get calendar_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      june_rows = JSON.parse(response.body)
      assert_equal %w[2026-06-01], june_rows.select { |o| o['source_operation_id'] == @master.id }.map { |o| o['date'] }
      get calendar_month_operations_path(year: 2026, month: 6), headers: @headers, as: :json
      assert_equal 1, JSON.parse(response.body).count { |o| o['source_operation_id'] == @master.id }
    end
  end

  test "POST /operations/:id/realize creates a real operation from the rule and hides that planned occurrence" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: '2026-08-01' }, headers: @headers, as: :json
      assert_response :created
      assert_equal 'application/json', response.media_type
      json = JSON.parse(response.body)
      assert_equal '2026-08-01', json['date']
      assert_equal @master.id, json['source_operation_id']
      assert_equal 800.0, json['amount'].to_f
      assert_nil json['planned']

      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      rows = JSON.parse(response.body)
      planned = rows.select { |o| o['planned'] == true }
      assert_empty planned
      real = rows.find { |o| o['id'] == json['id'] }
      assert real, 'the realized operation must appear as a real row'

      # deleting the real operation brings the planned occurrence back
      delete "/operations/#{json['id']}.json", headers: @headers, as: :json
      assert_response :success
      get calendar_month_operations_path(year: 2026, month: 8), headers: @headers, as: :json
      planned = JSON.parse(response.body).select { |o| o['planned'] == true }
      assert_equal 1, planned.size
      assert_equal '2026-08-01', planned.first['date']
    end
  end

  test "realize rejects a date that is not an occurrence, a master without active rule, bad params" do
    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{@master.id}/realize.json", params: { date: '2026-08-02' }, headers: @headers, as: :json
      assert_response :unprocessable_content

      post "/operations/#{@master.id}/realize.json", params: { date: 'not-a-date' }, headers: @headers, as: :json
      assert_response :unprocessable_content

      @master.recurrence_rule.update!(active: false)
      post "/operations/#{@master.id}/realize.json", params: { date: '2026-08-01' }, headers: @headers, as: :json
      assert_response :unprocessable_content

      post "/operations/999999/realize.json", params: { date: '2026-08-01' }, headers: @headers, as: :json
      assert_response :not_found
    end
  end

  test "realize returns 422 with the account_id error when the balance is insufficient" do
    empty = Account.create!(name: 'Conto vuoto', opening_balance: 0, opening_date: Date.new(2026, 6, 1), allow_negative: false)
    # master dated before opening_date: absorbed in the opening balance, no validation error on create
    master = Operation.create!(sign: '-', amount: 800, type_id: @type.id, user_id: @user.id, account_id: empty.id, date: Date.new(2026, 1, 1))
    master.create_recurrence_rule!(rule: { 'interval' => 1, 'type' => 3, 'week' => nil, 'wday' => nil, 'day_of_month' => 1, 'last_date' => nil }, active: true)

    travel_to Date.new(2026, 6, 15) do
      post "/operations/#{master.id}/realize.json", params: { date: '2026-08-01' }, headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal 'application/json', response.media_type
      assert_equal ['saldo del conto insufficiente'], JSON.parse(response.body)['account_id']
      assert_empty Operation.where(source_operation_id: master.id)
    end
  end

  test "realize requires auth and the operations:create scope for API tokens" do
    post "/operations/#{@master.id}/realize.json", params: { date: '2026-08-01' }, as: :json
    assert_response :unauthorized

    _r, create_token = ApiToken.create_with_token!(@user, name: 'c', scopes: ['operations:create'])
    _r, read_token = ApiToken.create_with_token!(@user, name: 'r', scopes: ['operations:read'])

    post "/operations/#{@master.id}/realize.json", params: { date: '2026-08-01' }, headers: { authorization: "Bearer #{read_token}" }, as: :json
    assert_response :forbidden

    post "/operations/#{@master.id}/realize.json", params: { date: '2026-08-01' }, headers: { authorization: "Bearer #{create_token}" }, as: :json
    assert_response :created
  end
end
