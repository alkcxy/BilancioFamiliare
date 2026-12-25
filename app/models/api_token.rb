class ApiToken < ApplicationRecord
  SCOPES = %w[
    operations:create operations:update operations:read
    types:create types:update types:read
    accounts:create accounts:update accounts:read
    accounts:create accounts:update accounts:read
    transfers:create transfers:update transfers:read
    recurrences:read recurrences:update
    users:read
  ].freeze
  DEFAULT_SCOPES = %w[types:read users:read operations:read].freeze

  belongs_to :user

  serialize :scopes, coder: JSON, type: Array

  validates :name, presence: true
  validates :token_digest, presence: true, uniqueness: true
  validate :scopes_must_be_known
  validate :expires_at_must_be_future, on: :create

  scope :active, -> { where(revoked_at: nil) }

  # Returns [record, plain_token]; the plain token is shown only once.
  def self.create_with_token!(user, name:, scopes: DEFAULT_SCOPES, expires_at: nil)
    token = SecureRandom.urlsafe_base64(32)
    record = create!(user: user, name: name, token_digest: digest(token), scopes: scopes.presence || DEFAULT_SCOPES, expires_at: expires_at)
    [record, token]
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def allows?(scope)
    scopes.include?(scope)
  end

  # Corrupt or non-array JSON in the column must fail closed, not crash auth
  def scopes
    super
  rescue ActiveRecord::SerializationTypeMismatch, JSON::ParserError
    []
  end

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  def self.authenticate_by_token(token)
    return nil if token.blank?

    active.where("expires_at IS NULL OR expires_at > ?", Time.current).find_by(token_digest: digest(token))
  end

  # Revocation must never fail on validations (e.g. outdated stored scopes):
  # skip callbacks/validations and write the columns directly.
  def revoke!
    update_columns(revoked_at: Time.current, updated_at: Time.current)
  end

  def revoked?
    revoked_at.present?
  end

  def touch_last_used!
    return if last_used_at && last_used_at > 1.minute.ago

    update_column(:last_used_at, Time.current)
  end

  private

  def scopes_must_be_known
    unknown = (scopes || []) - SCOPES
    errors.add(:scopes, "sconosciuti: #{unknown.join(', ')}") if unknown.any?
  end

  def expires_at_must_be_future
    errors.add(:expires_at, "deve essere nel futuro") if expires_at.present? && expires_at <= Time.current
  end
end
