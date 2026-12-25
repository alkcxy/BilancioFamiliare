# Shared input parsing and record lookup for the AI-facing consumers (the
# API v1 endpoint and the MCP tools), so both accept the same formats and
# resolve names or ids the same way.
module InputParsing
  module_function

  def parse_amount(raw)
    return nil if raw.blank?

    s = raw.to_s.gsub(/[€\s]/, "").tr(",", ".")
    s.match?(/\A\d+(\.\d{1,2})?\z/) ? s.to_f : nil
  end

  def parse_date(raw)
    return Date.current if raw.blank?

    Date.parse(raw.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  # Strict variant for params that require an explicit valid date: blank or
  # unparseable input yields nil, never a default.
  def parse_date_strict(raw)
    return nil if raw.blank?

    Date.parse(raw.to_s)
  rescue ArgumentError, TypeError
    nil
  end

  def parse_integer(raw)
    Integer(raw, exception: false)
  end

  def parse_bool(raw)
    case raw
    when true, "true", "1", 1 then true
    when false, "false", "0", 0 then false
    end
  end

  def find_account(raw)
    return nil if raw.blank?

    s = raw.to_s.strip
    if s.match?(/\A\d+\z/)
      Account.find_by(id: s)
    else
      Account.where("LOWER(name) = ?", s.downcase).first
    end
  end

  def find_type(raw, enabled_only: true)
    return nil if raw.blank?

    scope = enabled_only ? Type.enabled : Type.all
    s = raw.to_s.strip
    if s.match?(/\A\d+\z/)
      scope.find_by(id: s)
    else
      scope.where("LOWER(name) = ?", s.downcase).first
    end
  end

  def find_user(raw)
    return nil if raw.blank?

    s = raw.to_s.strip
    scope = User.where(blocked: false)
    if s.match?(/\A\d+\z/)
      scope.find_by(id: s)
    else
      scope.where("LOWER(name) = ? OR LOWER(email) = ?", s.downcase, s.downcase).first
    end
  end
end
