# A bank account or card used as the source of a payment (expense)
# or the destination of received money (income). Identified by IBAN.
class Account < ApplicationRecord
  IBAN_FORMAT = /\A[A-Z]{2}\d{2}[A-Z0-9]{1,30}\z/

  has_many :operations, dependent: :nullify

  before_validation :normalize_iban

  validates :name, presence: true, length: { maximum: 70 }, uniqueness: { case_sensitive: false }
  validates :iban, format: { with: IBAN_FORMAT }, uniqueness: { case_sensitive: false }, allow_nil: true

  private

  def normalize_iban
    self.iban = iban.to_s.delete(' ').upcase if iban.present?
  end
end
