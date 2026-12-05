module Api
  module V1
    # Simple, AI-friendly endpoint to log an expense with a Bearer token
    # (session JWT or personal API token). See docs/api-expenses.md.
    class OperationsController < ApplicationController
      RATE_LIMIT = 60
      WINDOW = 60

      @counters = {}
      @counters_mutex = Mutex.new

      class << self
        def throttled?(user_id)
          @counters_mutex.synchronize do
            now = Time.current
            c = (@counters[user_id] ||= { count: 0, reset_at: now + WINDOW.seconds })
            if now >= c[:reset_at]
              @counters[user_id] = c = { count: 0, reset_at: now + WINDOW.seconds }
            end
            c[:count] += 1
            c[:count] > RATE_LIMIT
          end
        end
      end

      before_action :authorize
      before_action :throttle!

      # POST /api/v1/operations
      def create
        amount = parse_amount(params[:amount])
        if amount.nil? || amount <= 0 || amount > 9_999_999_999.99
          return render json: { amount: ["non valido: #{params[:amount].inspect}"] }, status: :unprocessable_content
        end

        if params[:type].blank?
          names = Type.where(disabled: [false, nil]).order(:name).pluck(:name)
          return render json: { type: ["mancante: usa uno di: #{names.join(', ')}"] }, status: :unprocessable_content
        end
        type = resolve_type
        return render json: { type: ["non trovata: #{params[:type]}"] }, status: :unprocessable_content if type.nil?

        user = resolve_user
        return render json: { user: ["non trovato: #{params[:user]}"] }, status: :unprocessable_content if user.nil?

        sign = params[:sign].presence || '-'
        return render json: { sign: ["deve essere '+' o '-'"] }, status: :unprocessable_content unless ['+', '-'].include?(sign)

        date = params[:date].blank? ? Date.current : parse_date(params[:date])
        return render json: { date: ["non valida: #{params[:date]}"] }, status: :unprocessable_content if date.nil?

        account = resolve_account
        return render json: { account: ["non trovato: #{params[:account]}"] }, status: :unprocessable_content if account == :missing

        @operation = Operation.new(
          sign: sign,
          amount: amount,
          note: params[:note].presence,
          date: date,
          type: type,
          user: user,
          account: account,
          withdrawal_ids: params[:withdrawal_ids].is_a?(Array) ? params[:withdrawal_ids].map(&:to_i) : []
        )
        if @operation.save
          render json: operation_json(@operation), status: :created
        else
          render json: @operation.errors, status: :unprocessable_content
        end
      end

      private

      def throttle!
        if self.class.throttled?(current_user.id)
          render json: { error: 'Too many requests: max 60 per minute per user' }, status: 429
        end
      end

      def resolve_type
        raw = params[:type].to_s.strip
        scope = Type.where(disabled: [false, nil])
        if raw.match?(/\A\d+\z/)
          scope.find_by(id: raw)
        else
          scope.where('LOWER(name) = ?', raw.downcase).first
        end
      end

      # optional: blank means no account, :missing means the name/id matched nothing
      def resolve_account
        raw = params[:account]
        return nil if raw.blank?
        raw = raw.to_s.strip
        if raw.match?(/\A\d+\z/)
          Account.find_by(id: raw) || :missing
        else
          Account.where('LOWER(name) = ?', raw.downcase).first || :missing
        end
      end

      def resolve_user
        raw = params[:user]
        return current_user if raw.blank?
        raw = raw.to_s.strip
        if raw.match?(/\A\d+\z/)
          User.where(blocked: false).find_by(id: raw)
        else
          User.where(blocked: false).where('LOWER(name) = ? OR LOWER(email) = ?', raw.downcase, raw.downcase).first
        end
      end

      def parse_amount(raw)
        return nil if raw.blank?
        s = raw.to_s.gsub(/[€\s]/, '').tr(',', '.')
        return nil unless s.match?(/\A\d+(\.\d{1,2})?\z/)
        s.to_f
      end

      def parse_date(raw)
        Date.parse(raw.to_s)
      rescue ArgumentError, TypeError
        nil
      end

      def operation_json(op)
        op.as_json(
          only: [:id, :date, :note, :sign, :amount, :year, :month, :day],
          include: { type: { only: [:id, :name] }, user: { only: [:id, :name] }, account: { only: [:id, :name, :kind] } }
        )
      end
    end
  end
end
