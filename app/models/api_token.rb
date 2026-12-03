class ApiToken < ApplicationRecord
  belongs_to :user

  validates :name, presence: true
  validates :token_digest, presence: true, uniqueness: true

  scope :active, -> { where(revoked_at: nil) }

  # Returns [record, plain_token]; the plain token is shown only once.
  def self.create_with_token!(user, name:)
    token = SecureRandom.urlsafe_base64(32)
    record = create!(user: user, name: name, token_digest: digest(token))
    [record, token]
  end

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  def self.authenticate_by_token(token)
    return nil if token.blank?
    active.find_by(token_digest: digest(token))
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def revoked?
    revoked_at.present?
  end

  def touch_last_used!
    return if last_used_at && last_used_at > 1.minute.ago
    update_column(:last_used_at, Time.current)
  end
end
