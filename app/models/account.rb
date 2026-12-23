# A bank account, card, cash wallet or broker account. Identified by IBAN.
# kind drives behavior: 'cash' is the Contanti wallet, 'investment' a broker.
# opening_balance/opening_date define the tracked perimeter start: movements
# before opening_date are absorbed in the opening balance, not tracked per account.
class Account < ApplicationRecord
  KINDS = %w[bank cash investment].freeze

  has_many :movements_from, class_name: "Movement", foreign_key: :from_account_id, dependent: :nullify
  has_many :movements_to, class_name: "Movement", foreign_key: :to_account_id, dependent: :nullify
  belongs_to :user, optional: true

  # prepend: the association nullify callbacks must run after this one
  before_destroy :persist_direction_before_nullify, prepend: true

  validates :name, presence: true, length: { maximum: 70 }, uniqueness: { case_sensitive: false }
  validates :description, length: { maximum: 4000 }, presence: false
  validates :kind, inclusion: { in: KINDS }
  validates :opening_balance, numericality: true
  validates :opening_date, presence: true

  def cash?
    kind == "cash"
  end

  # Last date the account was touched by a movement
  # (drives the "stale value" hint on investment accounts)
  def last_activity_date
    self.class.last_activity_map[id]
  end

  # account_id => last activity date: opening_date is the baseline (the opening
  # balance itself is an update of the value), then movements in both directions
  def self.last_activity_map
    opening = pluck(:id, :opening_date).to_h
    incoming = Movement.group(:to_account_id).maximum(:date)
    outgoing = Movement.group(:from_account_id).maximum(:date)
    opening.keys.to_h do |id|
      [id, [opening[id], incoming[id], outgoing[id]].compact.max]
    end
  end

  # Balance as of a date, computed from movements only: opening (when reached)
  # + movements in - movements out, all within [opening_date, as_of].
  def balance(as_of = Date.current, except_transfer_id: nil)
    Movement.balance_for(self, as_of, except_movement_id: except_transfer_id)
  end

  private

  # Nullifying the sides would turn one-side movements into orphans without a
  # stored sign: persist the derived direction first so it survives the destroy.
  def persist_direction_before_nullify
    Movement.where(from_account_id: id, to_account_id: nil).update_all(sign: "-")
    Movement.where(to_account_id: id, from_account_id: nil).update_all(sign: "+")
  end
end
