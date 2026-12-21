# Validates and normalizes the input for creating an Operation. Shared by the
# AI HTTP endpoint (Api::V1::OperationsController) and the MCP tool, so the
# validation messages stay identical in both. `raw` can be an
# ActionController::Parameters or a plain Hash (string or symbol keys).
class OperationInput
  MAX_AMOUNT = 9_999_999_999.99

  def initialize(raw, current_user:)
    @raw = (raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h).with_indifferent_access
    @current_user = current_user
  end

  # The first validation failure, in the same order as the HTTP endpoint:
  # a hash like { amount: ["non valido: ..."] }, or empty when input is valid.
  def error
    @error ||= amount_error || type_error || user_error || sign_error || date_error || account_error || {}
  end

  def attributes
    {
      sign: sign_value, amount: amount_value, note: @raw[:note].presence, date: date_value,
      type: type_value, user: user_value, account: account_value
    }
  end

  private

  def amount_value
    return @amount_value if defined?(@amount_value)

    raw = @raw[:amount]
    @amount_value = if raw.blank?
                      nil
                    else
                      s = raw.to_s.gsub(/[€\s]/, "").tr(",", ".")
                      s.match?(/\A\d+(\.\d{1,2})?\z/) ? s.to_f : nil
                    end
  end

  def amount_error
    return if amount_value&.positive? && amount_value <= MAX_AMOUNT

    { amount: ["non valido: #{@raw[:amount].inspect}"] }
  end

  def type_value
    return @type_value if defined?(@type_value)

    raw = @raw[:type].to_s.strip
    scope = Type.where(disabled: [false, nil])
    @type_value = if raw.match?(/\A\d+\z/)
                    scope.find_by(id: raw)
                  else
                    scope.where("LOWER(name) = ?", raw.downcase).first
                  end
  end

  def type_error
    if @raw[:type].blank?
      names = Type.where(disabled: [false, nil]).order(:name).pluck(:name)
      return { type: ["mancante: usa uno di: #{names.join(', ')}"] }
    end
    return if type_value

    { type: ["non trovata: #{@raw[:type]}"] }
  end

  def user_value
    return @user_value if defined?(@user_value)

    raw = @raw[:user]
    return @user_value = @current_user if raw.blank?

    raw = raw.to_s.strip
    @user_value = if raw.match?(/\A\d+\z/)
                    User.where(blocked: false).find_by(id: raw)
                  else
                    User.where(blocked: false).where("LOWER(name) = ? OR LOWER(email) = ?", raw.downcase, raw.downcase).first
                  end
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

    raw = @raw[:date]
    @date_value = if raw.blank?
                    Date.current
                  else
                    begin
                      Date.parse(raw.to_s)
                    rescue ArgumentError, TypeError
                      nil
                    end
                  end
  end

  def date_error
    return if date_value

    { date: ["non valida: #{@raw[:date]}"] }
  end

  def account_value
    return @account_value if defined?(@account_value)

    raw = @raw[:account]
    return @account_value = nil if raw.blank?

    raw = raw.to_s.strip
    @account_value = if raw.match?(/\A\d+\z/)
                       Account.find_by(id: raw) || :missing
                     else
                       Account.where("LOWER(name) = ?", raw.downcase).first || :missing
                     end
  end

  def account_error
    return unless account_value == :missing

    { account: ["non trovato: #{@raw[:account]}"] }
  end
end
