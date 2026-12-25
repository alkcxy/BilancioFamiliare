# planned rows are virtual dups of the master: include the master's updated_at
# in the key so editing/suppressing the master invalidates the cached fragment.
# type/user/account are in the key because the fragment embeds their data.
# v3: the fragment now embeds direction, so old v2 fragments must not be served.
base_key = operation.persisted? ? operation : [:planned, operation.recurrence_master_id, operation.date, operation.updated_at]
cache_key = ["v3", base_key, operation.type, operation.user, operation.account].compact
json.cache! cache_key do
  json.extract! operation, :id, :note, :sign, :type_id, :user_id, :account_id, :source_operation_id, :date, :year, :month, :day
  if operation.planned?
    json.planned true
    json.master_id operation.recurrence_master_id
  end
  if !operation.planned? && operation.recurrence_rule
    r = operation.recurrence_rule.rule.with_indifferent_access
    json.repeat operation.recurrence_rule.active? ? 1 : 0
    json.interval_repeat r[:interval]
    json.type_repeat r[:type]&.to_s
    json.week_repeat r[:week]&.to_s
    json.wday_repeat r[:wday]&.to_s
    json.day_of_month_repeat r[:day_of_month]&.to_s
    json.last_date_repeat r[:last_date]
    json.suppressed r[:suppressed] || []
    json.realized operation.realized_operations.sort_by(&:date).map { |o| { id: o.id, date: o.date.iso8601 } }
  end
  json.type do
    json.id operation.type.id
    json.name operation.type.name
    if operation.type.spending_roof
      json.spending_roof operation.type.spending_roof.to_f
    end
    if operation.type.spending_limit
      json.spending_limit operation.type.spending_limit
    end
  end
  json.user do
    json.id operation.user.id
    json.name operation.user.name
  end
  if operation.account
    json.account do
      json.id operation.account.id
      json.name operation.account.name
      json.iban operation.account.iban
      json.cash operation.account&.cash?
    end
  end
  json.amount operation.amount.to_f
  # net signed amount for display subtotals: costs positive, refunds negative,
  # internal giroconti zero (same rule as the backend statistics)
  json.signed_amount Movement.signed_amount(operation)
  json.direction operation.direction
  json.created_at operation.created_at.to_i
  json.updated_at operation.updated_at.to_i
  json.url(operation.persisted? ? operation_url(operation.id, format: :json) : nil)
  # recurrence group (master or realized child): siblings + future planned occurrences
  if !operation.planned? && params[:action] == 'show'
    rec_master = operation.recurrence_rule ? operation : operation.source_operation
    # the group is emitted for realized children (historical link to the master)
    # and for masters only while their rule is active
    if rec_master && (operation.source_operation_id.present? || rec_master.recurrence_rule&.active?)
      json.recurrence do
        json.master_id rec_master.id
        json.master_date rec_master.date.iso8601
        json.siblings rec_master.realized_operations.reject { |o| o.id == operation.id }.sort_by(&:date)
                             .map { |o| { id: o.id, date: o.date.iso8601, amount: o.amount.to_f, sign: o.sign } }
        rule = rec_master.recurrence_rule
        if rule&.active?
          realized_iso = rec_master.realized_operations.map { |o| o.date.iso8601 }.to_set
          suppressed = Repeatable.parse_date_list(rule.rule['suppressed'])
          json.suppressed suppressed.to_a.map(&:iso8601).sort
          horizon = Date.current >> 12
          planned = Repeatable.occurrence_dates(rule.rule, rec_master.start_date, horizon).filter_map do |d|
            iso = d.iso8601
            { date: iso, amount: rec_master.amount.to_f, sign: rec_master.sign } if d >= Date.current && !realized_iso.include?(iso) && !suppressed.include?(d)
          end
          json.planned planned
        else
          json.planned []
          json.suppressed []
        end
      end
    end
  end
end
