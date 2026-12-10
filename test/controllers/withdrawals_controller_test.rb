require 'test_helper'

class WithdrawalsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @withdrawal = withdrawals(:one)
    @user = users(:one)
    @headers = auth_headers(@user)
  end

  test "should get index" do
    get withdrawals_url, headers: @headers, as: :json
    assert_response :success
  end

  test "should get new" do
    get new_withdrawal_url, headers: @headers, as: :json
    assert_response :success
  end

  test "should create withdrawal" do
    assert_difference('Withdrawal.count') do
      post withdrawals_url, params: { withdrawal: { amount: @withdrawal.amount, date: @withdrawal.date, user_id: @user.id, account_id: accounts(:one).id } }, headers: @headers, as: :json
    end

    assert_response :created
  end

  test "should show withdrawal" do
    get withdrawal_url(@withdrawal), headers: @headers, as: :json
    assert_response :success
  end

  test "show includes the linked operations" do
    get withdrawal_url(@withdrawal), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    ids = json['operations'].map { |o| o['id'] }
    assert_includes ids, operations(:one).id
  end

  test "show exposes the remaining amount" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    Operation.create!(amount: 30, date: Date.today, sign: '-', type: types(:one), user: @user, account: accounts(:one), withdrawal_ids: [w.id])
    get withdrawal_url(w), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 70.0, json['remaining']
  end

  test "should get edit" do
    get edit_withdrawal_url(@withdrawal), headers: @headers, as: :json
    assert_response :success
  end

  test "should update withdrawal" do
    patch withdrawal_url(@withdrawal), params: { withdrawal: { amount: @withdrawal.amount, date: @withdrawal.date } }, headers: @headers, as: :json
    assert_response :success
  end

  test "should archive a withdrawal via update with archive and complete params" do
    w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    patch withdrawal_url(w), params: { withdrawal: { archive: true, complete: true } }, headers: @headers, as: :json
    assert_response :success
    assert_equal true, w.reload.archive
    assert_equal true, w.complete
    assert_equal 100, w.amount
  end

  test "should destroy withdrawal" do
    assert_difference('Withdrawal.count', -1) do
      delete withdrawal_url(@withdrawal), headers: @headers, as: :json
    end

    assert_response :no_content
  end

  test "should get all withdrawals" do
    get all_withdrawals_path, headers: @headers, as: :json
    assert_response :success
  end

  test "index with user_id returns only that user's open withdrawals" do
    get withdrawals_url(user_id: @user.id), headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body)['withdrawals'].map { |w| w['id'] }
    assert_includes ids, withdrawals(:one).id
    assert_not_includes ids, withdrawals(:two).id
  end

  test "index with user_id excludes complete withdrawals" do
    w = Withdrawal.create!(amount: 50, date: Date.today, user: @user, account: accounts(:one), complete: true)
    get withdrawals_url(user_id: @user.id), headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body)['withdrawals'].map { |w| w['id'] }
    assert_not_includes ids, w.id
  end

  test "index without user_id returns all open withdrawals" do
    get withdrawals_url, headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body)['withdrawals'].map { |w| w['id'] }
    assert_includes ids, withdrawals(:one).id
    assert_includes ids, withdrawals(:two).id
  end

  test "should get archive withdrawals" do
    get archive_withdrawals_path, headers: @headers, as: :json
    assert_response :success
  end

  test "income_candidates returns open withdrawals matching amount with no income link" do
    t = operations(:one).type
    cash = accounts(:cash)
    match = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one), note: 'candidato')
    other_amount = Withdrawal.create!(amount: 50, date: Date.today, user: @user, account: accounts(:one))
    complete_w = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one), complete: true)
    other_user_w = Withdrawal.create!(amount: 100, date: Date.today, user: users(:two))
    income_op = Operation.create!(amount: 100, date: Date.today, sign: '+', type: t, user: @user, account: cash)
    auto_w = income_op.withdrawals.first

    get income_candidates_withdrawals_path(user_id: @user.id, account_id: accounts(:one).id, amount: 100), headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body).map { |w| w['id'] }
    assert_includes ids, match.id
    assert_not_includes ids, other_amount.id
    assert_not_includes ids, complete_w.id
    assert_not_includes ids, other_user_w.id
    assert_not_includes ids, auto_w.id
  end

  test "income_candidates includes the withdrawal linked to the given operation (edit self)" do
    t = operations(:one).type
    cash = accounts(:cash)
    income_op = Operation.create!(amount: 100, date: Date.today, sign: '+', type: t, user: @user, account: cash)
    auto_w = income_op.withdrawals.first

    get income_candidates_withdrawals_path(user_id: @user.id, account_id: accounts(:one).id, amount: 100, operation_id: income_op.id), headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body).map { |w| w['id'] }
    assert_includes ids, auto_w.id
  end

  test "income_candidates rejects invalid amount" do
    [0, 'abc', ''].each do |bad|
      get income_candidates_withdrawals_path(user_id: @user.id, account_id: accounts(:one).id, amount: bad), headers: @headers, as: :json
      assert_response :unprocessable_content
      assert_equal 'application/json', response.media_type
      assert_equal 'invalid amount', JSON.parse(response.body)['error']
    end
  end

  test "income_candidates excludes archived withdrawals and defaults to the current user" do
    archived = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one), archive: true, complete: true)
    match = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))
    other = Withdrawal.create!(amount: 100, date: Date.today, user: users(:two))

    get income_candidates_withdrawals_path(amount: 100), headers: @headers, as: :json
    assert_response :success
    ids = JSON.parse(response.body).map { |w| w['id'] }
    assert_includes ids, match.id
    assert_not_includes ids, archived.id
    assert_not_includes ids, other.id
  end

  test "income_candidates returns 401 without auth token" do
    get income_candidates_withdrawals_path(user_id: @user.id, account_id: accounts(:one).id, amount: 100), as: :json
    assert_response :unauthorized
  end

  test "index exposes income_linked true only for withdrawals linked to an income operation" do
    t = operations(:one).type
    cash = accounts(:cash)
    income_op = Operation.create!(amount: 100, date: Date.today, sign: '+', type: t, user: @user, account: cash)
    auto_w = income_op.withdrawals.first
    plain = Withdrawal.create!(amount: 100, date: Date.today, user: @user, account: accounts(:one))

    get withdrawals_url, headers: @headers, as: :json
    assert_response :success
    by_id = JSON.parse(response.body)['withdrawals'].index_by { |w| w['id'] }
    assert_equal true, by_id[auto_w.id]['income_linked']
    assert_equal false, by_id[plain.id]['income_linked']
  end

  test "index paginates with 30 per page by default and exposes total" do
    35.times { |i| Withdrawal.create!(amount: 10 + i, date: Date.today, user: @user, account: accounts(:one)) }
    get withdrawals_url, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json['page']
    assert_equal 30, json['per_page']
    assert_equal 30, json['withdrawals'].size
    assert_equal Withdrawal.where(complete: false).count, json['total']

    get withdrawals_url(page: 2), headers: @headers, as: :json
    assert_response :success
    json2 = JSON.parse(response.body)
    assert_equal 2, json2['page']
    assert_equal json['total'] - 30, json2['withdrawals'].size
  end

  test "index caps per_page at 100 and keeps the user_id filter while paginating" do
    other = users(:two)
    35.times { Withdrawal.create!(amount: 10, date: Date.today, user: @user, account: accounts(:one)) }
    5.times { Withdrawal.create!(amount: 10, date: Date.today, user: other) }
    get withdrawals_url(user_id: @user.id, account_id: accounts(:one).id, per_page: 500), headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 100, json['per_page']
    assert_equal Withdrawal.where(complete: false, user_id: @user.id).count, json['total']
    assert json['withdrawals'].all? { |w| w['user_id'] == @user.id }
  end

  test "all and archive are paginated too" do
    get all_withdrawals_url, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json['page']
    assert_equal 30, json['per_page']
    assert json.key?('total') && json.key?('withdrawals')

    get archive_withdrawals_path, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert json.key?('total') && json.key?('withdrawals')
  end

  test "create with invalid params returns unprocessable entity" do
    post withdrawals_url, params: { withdrawal: { amount: nil, date: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "update with invalid params returns unprocessable entity" do
    patch withdrawal_url(@withdrawal), params: { withdrawal: { amount: nil } }, headers: @headers, as: :json
    assert_response :unprocessable_content
  end

  test "should return 401 without auth token" do
    get withdrawals_url, as: :json
    assert_response :unauthorized
  end

  test "show response contains expected fields" do
    get withdrawal_url(@withdrawal), headers: @headers, as: :json
    json = JSON.parse(response.body)
    %w[id amount date user_id year month day user url].each { |f| assert json.key?(f), "missing field: #{f}" }
    assert json["user"].key?("id")
    assert json["user"].key?("name")
  end

  test "check_duplicates returns kind=probable for amount within 2.00 on same date" do
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: @withdrawal.date, amount: @withdrawal.amount.to_f + 1.50 }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert json[0]['matches'].any? { |m| m['kind'] == 'probable' }
  end

  test "check_duplicates returns probable when date differs by 1 day and amount matches" do
    next_day = @withdrawal.date + 1.day
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: next_day, amount: @withdrawal.amount }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert json[0]['matches'].any? { |m| m['kind'] == 'probable' }
  end

  test "check_duplicates returns possible for exact amount when date differs by 2 days and no note" do
    two_days_later = @withdrawal.date + 2.days
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: two_days_later, amount: @withdrawal.amount }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert json[0]['matches'].any? { |m| m['kind'] == 'possible' }
  end

  test "check_duplicates returns empty when date differs by 3 or more days" do
    far_date = @withdrawal.date + 3.days
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: far_date, amount: @withdrawal.amount }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns empty when import date is before existing record" do
    prior_date = @withdrawal.date - 1.day
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: prior_date, amount: @withdrawal.amount }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns empty when amount differs by more than 2.00 and no note" do
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: @withdrawal.date, amount: @withdrawal.amount.to_f + 3.00 }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates matches by similar note and amount within 2.00 with kind=possible" do
    two_days_later = @withdrawal.date + 2.days
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: two_days_later, amount: @withdrawal.amount.to_f + 1.50, note: 'clacla' }]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert json[0]['matches'].any? { |m| m['kind'] == 'possible' }
    assert json[0]['matches'].first.key?('note')
  end

  test "check_duplicates returns empty when note matches but amount differs by more than 2.00" do
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: @withdrawal.date, amount: 9999, note: 'clacla' }]
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_duplicates returns user_name in match response" do
    post check_duplicates_withdrawals_path, params: {
      rows: [{ date: @withdrawal.date, amount: @withdrawal.amount }]
    }, headers: @headers, as: :json
    json = JSON.parse(response.body)
    assert json[0]['matches'].first.key?('user_name')
    assert_not_nil json[0]['matches'].first['user_name']
  end

  test "check_contextual returns match for same month and same amount" do
    post check_contextual_withdrawals_path, params: {
      row: { date: '2018-03-01', amount: @withdrawal.amount }
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert json.any? { |m| m['id'] == @withdrawal.id }
    assert json.all? { |m| m['kind'] == 'contextual' }
  end

  test "check_contextual returns match for same month by note similarity" do
    post check_contextual_withdrawals_path, params: {
      row: { date: '2018-03-01', amount: 9999, note: 'clacla' }
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert json.any? { |m| m['id'] == @withdrawal.id }
  end

  test "check_contextual returns empty for different month" do
    post check_contextual_withdrawals_path, params: {
      row: { date: '2018-04-01', amount: @withdrawal.amount }
    }, headers: @headers, as: :json
    assert_response :success
    assert_empty JSON.parse(response.body)
  end

  test "check_contextual respects exclude_ids" do
    post check_contextual_withdrawals_path, params: {
      row: { date: '2018-03-01', amount: @withdrawal.amount },
      exclude_ids: [@withdrawal.id]
    }, headers: @headers, as: :json
    assert_response :success
    json = JSON.parse(response.body)
    assert json.none? { |m| m['id'] == @withdrawal.id }
  end
  test "create with a valid account_id returns 201 and the account in JSON" do
    account = accounts(:one)
    assert_difference('Withdrawal.count') do
      post withdrawals_url, params: { withdrawal: { amount: 100, date: Date.current, account_id: account.id } }, headers: @headers, as: :json
    end
    assert_response :created
    json = JSON.parse(response.body)
    assert_equal account.id, json['account_id']
    assert_equal false, json['auto']
    assert_equal account.id, json['account']['id']
    assert_equal account.name, json['account']['name']
    assert_equal account.cash?, json['account']['cash']
  end

  test "create with a nonexistent account_id returns 422 with an account_id error" do
    assert_no_difference('Withdrawal.count') do
      post withdrawals_url, params: { withdrawal: { amount: 100, date: Date.current, account_id: 999999 } }, headers: @headers, as: :json
    end
    assert_response :unprocessable_content
    assert JSON.parse(response.body)['account_id'].any?
  end

  test "create without account_id is allowed and returns a null account" do
    post withdrawals_url, params: { withdrawal: { amount: 100, date: Date.current } }, headers: @headers, as: :json
    assert_response :created
    json = JSON.parse(response.body)
    assert json.key?('account_id')
    assert_nil json['account_id']
    assert json.key?('account')
    assert_nil json['account']
  end

  test "update can set and clear account_id" do
    account = accounts(:two)
    patch withdrawal_url(@withdrawal), params: { withdrawal: { account_id: account.id } }, headers: @headers, as: :json
    assert_response :success
    assert_equal account.id, JSON.parse(response.body)['account_id']
    patch withdrawal_url(@withdrawal), params: { withdrawal: { account_id: nil } }, headers: @headers, as: :json
    assert_response :success
    assert_nil @withdrawal.reload.account_id
  end

  test "update with a nonexistent account_id returns 422" do
    patch withdrawal_url(@withdrawal), params: { withdrawal: { account_id: 999999 } }, headers: @headers, as: :json
    assert_response :unprocessable_content
    assert JSON.parse(response.body)['account_id'].any?
  end

  test "index, all, archive and show include the linked account and the auto flag" do
    account = accounts(:one)
    open_w = Withdrawal.create!(amount: 100, date: Date.current, user: @user, account: account)
    archived_w = Withdrawal.create!(amount: 80, date: Date.current, user: @user, account: account, archive: true)

    get withdrawals_url, headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body)['withdrawals'].find { |x| x['id'] == open_w.id }
    assert_equal account.name, row['account']['name']
    assert_equal false, row['auto']

    get all_withdrawals_path, headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body)['withdrawals'].find { |x| x['id'] == open_w.id }
    assert_equal account.id, row['account_id']

    get archive_withdrawals_path, headers: @headers, as: :json
    assert_response :success
    row = JSON.parse(response.body)['withdrawals'].find { |x| x['id'] == archived_w.id }
    assert_equal account.name, row['account']['name']

    get withdrawal_url(open_w), headers: @headers, as: :json
    assert_response :success
    assert_equal account.name, JSON.parse(response.body)['account']['name']
  end
end
