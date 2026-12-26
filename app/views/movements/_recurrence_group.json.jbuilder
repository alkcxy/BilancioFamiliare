# Recurrence group for the detail pages of both facades: emitted for realized
# children (historical link to the master) and for masters only while their
# rule is active. The group data comes from Movement#recurrence_group, shared
# with the recurrences index.
if !movement.planned? && params[:action] == "show"
  rec_master = movement.recurrence_rule ? movement : movement.source_movement
  if rec_master && (movement.source_movement_id.present? || rec_master.recurrence_rule&.active?)
    json.recurrence rec_master.recurrence_group(except_movement_id: movement.id)
  end
end
