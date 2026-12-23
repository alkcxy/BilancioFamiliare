# Validates and normalizes the input for creating an operation movement.
# Shared by the AI HTTP endpoint and the MCP tool, so validation messages
# stay identical. `raw` can be an ActionController::Parameters or a plain Hash.
class OperationInput
  MAX_AMOUNT = 9_999_999_999.99
  PERMITTED_KEYS = %w[amount type sign date account user note].freeze

  def initialize(raw, current_user:)
    @raw = (raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h)
           .with_indifferent_access.slice(*PERMITTED_KEYS)
    @current_user = current_user
  end

  # The first validation failure, in the same order as the HTTP endpoint:
  # a hash like { amount: ["non valido: ..."] }, or empty when input is valid.
  def error
    @error ||= amount_error || type_error || user_error || sign_error || date_error || account_error || {}
  end

  # Movement-ready attributes: the sign maps onto the sides ("-" exits from
  # the account, "+" enters it); a missing account is an orphan movement that
  # keeps the stored sign.
  def attributes
    attrs = {
      amount: amount_value, note: @raw[:note].presence, date: date_value,
      type: type_value, user: user_value
    }
    if account_value.nil?
      attrs[:from_account_id] = nil
      attrs[:to_account_id] = nil
      attrs[:sign] = sign_value
    elsif sign_value == "+"
      attrs[:from_account_id] = nil
      attrs[:to_account_id] = account_value.id
      attrs[:sign] = nil
    else
      attrs[:from_account_id] = account_value.id
      attrs[:to_account_id] = nil
      attrs[:sign] = nil
    end
    attrs
  end

  private

  def amount_value
    return @amount_value if defined?(@amount_value)

    @amount_value = InputParsing.parse_amount(@raw[:amount])
  end

  def amount_error
    return if amount_value&.positive? && amount_value <= MAX_AMOUNT

    { amount: ["non valido: #{@raw[:amount].inspect}"] }
  end

  def type_value
    return @type_value if defined?(@type_value)

    @type_value = InputParsing.find_type(@raw[:type])
  end

  def type_error
    if @raw[:type].blank?
      names = Type.enabled.order(:name).pluck(:name)
      return { type: ["mancante: usa uno di: #{names.join(', ')}"] }
    end
    return if type_value

    { type: ["non trovata: #{@raw[:type]}"] }
  end

  def user_value
    return @user_value if defined?(@user_value)

    return @user_value = @current_user if @raw[:user].blank?

    @user_value = InputParsing.find_user(@raw[:user])
  end

  def user_error
    return if @raw[:user].blank? || user_value

    { user: ["non trovato: #{@raw[:user]}"] }
  end

  def sign_value
    @sign_value ||= @raw[:sign].presence || "-"
  end

  def sign_error
    return if %w[+ -].include?(sign_value)

    { sign: ["deve essere '+' o '-'"] }
  end

  def date_value
    return @date_value if defined?(@date_value)

    @date_value = InputParsing.parse_date(@raw[:date])
  end

  def date_error
    return if date_value

    { date: ["non valida: #{@raw[:date]}"] }
  end

  def account_value
    return @account_value if defined?(@account_value)

    return @account_value = nil if @raw[:account].blank?

    @account_value = InputParsing.find_account(@raw[:account]) || :missing
  end

  def account_error
    return unless account_value == :missing

    { account: ["non trovato: #{@raw[:account]}"] }
  end
end
