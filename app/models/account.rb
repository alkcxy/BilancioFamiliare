# == Schema Information
#
# Table name: accounts
#
#  id         :integer          not null, primary key
#  name       :string           not null
#  kind       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

# A bank account, card or cash wallet used as the source of a payment
# (expense) or the destination of received money (income).
class Account < ApplicationRecord
  KINDS = %w[bank card cash other].freeze

  has_many :operations, dependent: :nullify

  validates :name, presence: true, length: { maximum: 70 }, uniqueness: { case_sensitive: false }
  validates :kind, inclusion: { in: KINDS }
end
