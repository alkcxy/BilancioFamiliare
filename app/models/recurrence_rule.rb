# == Schema Information
#
# Table name: recurrence_rules
#
#  id           :integer          not null, primary key
#  operation_id :integer          not null
#  rule         :json             not null
#  active       :boolean          default(TRUE), not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#
class RecurrenceRule < ApplicationRecord
  # The column keeps its legacy name (operation_id) because the ids of the
  # copied operations are preserved in movements; it now points at movements.
  belongs_to :movement, foreign_key: :operation_id, optional: true

  # on MariaDB t.json is LONGTEXT + json_valid check: serialize is what makes
  # the attribute round-trip as JSON through the text column
  serialize :rule, coder: JSON

  validates :rule, presence: true
  validates :operation_id, uniqueness: true
end
