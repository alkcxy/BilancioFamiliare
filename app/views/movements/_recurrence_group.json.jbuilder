# Recurrence group for the detail pages of both facades: emitted for realized
# children (historical link to the master) and for masters only while their
# rule is active.
if !movement.planned? && params[:action] == "show"
  rec_master = movement.recurrence_rule ? movement : movement.source_movement
  if rec_master && (movement.source_movement_id.present? || rec_master.recurrence_rule&.active?)
    json.recurrence do
      json.master_id rec_master.id
      json.master_date rec_master.date.iso8601
      json.siblings(rec_master.realized_movements.reject { |m| m.id == movement.id }.sort_by(&:date).map { |m| { id: m.id, date: m.date.iso8601, amount: m.amount.to_f, sign: m.sign } })
      rule = rec_master.recurrence_rule
      if rule&.active?
        realized_iso = rec_master.realized_movements.map { |m| m.date.iso8601 }.to_set
        suppressed = Repeatable.parse_date_list(rule.rule["suppressed"])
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
