# Base class for the Bilancio MCP tools. Shares the error/text responses and
# the record resolution rules (by name or id) used by the HTTP API, so every
# tool behaves the same. Subclasses declare tool_name, description,
# input_schema and implement call(server_context:, **args).
class BilancioTool < MCP::Tool
  class << self
    private

    def error_response(message)
      MCP::Tool::Response.new([{ type: "text", text: message }], error: true)
    end

    def text_response(text)
      MCP::Tool::Response.new([{ type: "text", text: text }])
    end

    def json_response(object)
      text_response(JSON.generate(object))
    end

    def current_user(server_context)
      User.find_by(id: server_context.auth_info&.subject)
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

    def parse_date(raw)
      return Date.current if raw.blank?

      Date.parse(raw.to_s)
    rescue ArgumentError, TypeError
      nil
    end

    def parse_amount(raw)
      return nil if raw.blank?

      s = raw.to_s.gsub(/[€\s]/, "").tr(",", ".")
      s.match?(/\A\d+(\.\d{1,2})?\z/) ? s.to_f : nil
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

    def operation_json(op)
      { id: op.id, date: op.date.to_s, sign: op.sign, amount: op.amount.to_f, note: op.note,
        type: op.type&.name, account: op.account&.name, user: op.user&.name }
    end

    def account_json(account)
      { id: account.id, name: account.name, kind: account.kind, iban: account.iban,
        opening_balance: account.opening_balance.to_f, opening_date: account.opening_date.to_s,
        allow_negative: account.allow_negative, balance: account.balance.to_f,
        user: account.user&.name, description: account.description }
    end

    def transfer_json(transfer)
      { id: transfer.id, date: transfer.date.to_s, amount: transfer.amount.to_f, note: transfer.note,
        from_account: transfer.from_account&.name, to_account: transfer.to_account&.name,
        adjustment: transfer.adjustment?, user: transfer.user&.name }
    end

    def type_json(type)
      { id: type.id, name: type.name, description: type.description, income: type.income,
        disabled: type.disabled, spending_roof: type.spending_roof&.to_f,
        master_type: type.master_type&.name }
    end

    def user_json(user)
      { id: user.id, name: user.name, email: user.email, blocked: user.blocked }
    end
  end
end
