# Base class for the Bilancio MCP tools: shared responses, input parsing
# (via InputParsing) and compact JSON rendering (via CompactJson), so every
# tool behaves like the HTTP API.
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
      InputParsing.find_account(raw)
    end

    def find_type(raw, enabled_only: true)
      InputParsing.find_type(raw, enabled_only: enabled_only)
    end

    def find_user(raw)
      InputParsing.find_user(raw)
    end

    def parse_date(raw)
      InputParsing.parse_date(raw)
    end

    def parse_amount(raw)
      InputParsing.parse_amount(raw)
    end

    def parse_integer(raw)
      InputParsing.parse_integer(raw)
    end

    def parse_bool(raw)
      InputParsing.parse_bool(raw)
    end

    def operation_json(op)
      CompactJson.operation_json(op)
    end

    def account_json(account)
      CompactJson.account_json(account)
    end

    def transfer_json(transfer)
      CompactJson.transfer_json(transfer)
    end

    def type_json(type)
      CompactJson.type_json(type)
    end

    def user_json(user)
      CompactJson.user_json(user)
    end

    # Applies the year/month filters. Returns [scope, nil] or [nil, error].
    def filter_year_month(scope, args)
      return [scope, nil] if args[:year].blank?

      year = parse_integer(args[:year])
      return [nil, "anno non valido: #{args[:year].inspect}"] if year.nil?

      scope = scope.where(year: year)
      if args[:month].present?
        month = parse_integer(args[:month])
        return [nil, "mese non valido: #{args[:month].inspect}"] if month.nil? || !(1..12).cover?(month)

        scope = scope.where(month: month)
      end
      [scope, nil]
    end

    # Returns [limit, nil] or [nil, error].
    def parse_limit(raw, default: 50, max: 200)
      return [default, nil] if raw.blank?

      limit = parse_integer(raw)
      return [nil, "limite non valido: #{raw.inspect}"] if limit.nil? || limit < 1

      [[limit, max].min, nil]
    end

    def save_response(record)
      return json_response(yield(record)) if record.save

      error_response(record.errors.full_messages.join("; "))
    end

    def update_response(record, attrs)
      return error_response("nessun campo da aggiornare") if attrs.empty?
      return json_response(yield(record.reload)) if record.update(attrs)

      error_response(record.errors.full_messages.join("; "))
    end

    # Each assign_* copies args[field] into attrs (after validation) and returns
    # nil, or returns the error message without touching attrs. Chain them with
    # || and return error_response(error) if error.
    def assign_raw(attrs, args, *fields)
      fields.each { |f| attrs[f] = args[f] if args.key?(f) }
      nil
    end

    def assign_amount(attrs, args, field, as: field, max: nil, positive: false, error_label: "importo non valido")
      return nil unless args.key?(field)

      amount = parse_amount(args[field])
      return "#{error_label}: #{args[field].inspect}" if amount.nil? || (positive && amount <= 0) || (max && amount > max)

      attrs[as] = amount
      nil
    end

    def assign_date(attrs, args, field, as: field, error_label: "data non valida")
      return nil unless args.key?(field)

      date = parse_date(args[field])
      return "#{error_label}: #{args[field].inspect}" if date.nil?

      attrs[as] = date
      nil
    end

    def assign_bool(attrs, args, field, error_label: nil)
      return nil unless args.key?(field)

      value = parse_bool(args[field])
      return "#{error_label || "#{field} non valido"}: #{args[field].inspect}" if value.nil?

      attrs[field] = value
      nil
    end

    def assign_account(attrs, args, field, as:, error_label:)
      return nil unless args.key?(field)

      account = find_account(args[field])
      return "#{error_label}: #{args[field]}" if account.nil?

      attrs[as] = account.id
      nil
    end

    def assign_type(attrs, args, field, as: :type_id, enabled_only: true, error_label: "categoria non trovata")
      return nil unless args.key?(field)

      type = find_type(args[field], enabled_only: enabled_only)
      return "#{error_label}: #{args[field]}" if type.nil?

      attrs[as] = type.id
      nil
    end

    def assign_user(attrs, args, field, as: :user_id)
      return nil unless args.key?(field)

      user = find_user(args[field])
      return "utente non trovato: #{args[field]}" if user.nil?

      attrs[as] = user.id
      nil
    end
  end
end
