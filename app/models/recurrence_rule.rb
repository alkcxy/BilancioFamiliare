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
  belongs_to :operation

  serialize :rule, coder: JSON

  validates :rule, presence: true
  validates :operation_id, uniqueness: true
end
