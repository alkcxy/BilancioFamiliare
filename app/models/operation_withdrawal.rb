class OperationWithdrawal < ApplicationRecord
  belongs_to :operation, touch: true
  belongs_to :withdrawal, touch: true
end
