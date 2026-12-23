# == Schema Information
#
# Table name: types
#
#  id             :integer          not null, primary key
#  name           :string           not null
#  description    :string
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  master_type_id :integer
#  spending_roof  :decimal(12, 2)
#

class Type < ApplicationRecord
  validates :name, presence: true, length: { maximum: 70 }, allow_nil: false
  validates :description, length: { maximum: 4000 }, allow_nil: true, presence: false

  # Movements keep existing without the category when it is deleted; the
  # operation-kind ones are deleted instead, like the legacy operations were.
  has_many :movements, dependent: :nullify
  has_many :synonyms, class_name: name, foreign_key: "master_type_id"
  belongs_to :master_type, class_name: name, optional: true

  before_destroy :delete_operation_movements, prepend: true

  scope :enabled, -> { where(disabled: false) }
  scope :disabled, -> { where(disabled: true) }

  after_save do
    update_column :master_type_id, id if master_type_id.blank?
  end

  serialize :spending_limit, coder: JSON

  private

  def delete_operation_movements
    Movement.operations.where(type_id: id).delete_all
  end
end
