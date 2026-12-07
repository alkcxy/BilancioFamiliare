# A bank account or card used as the source of a payment (expense)
# or the destination of received money (income). Identified by IBAN.
class Account < ApplicationRecord
  has_many :operations, dependent: :nullify
  has_many :withdrawals, dependent: :nullify

  validates :name, presence: true, length: { maximum: 70 }, uniqueness: { case_sensitive: false }
end
