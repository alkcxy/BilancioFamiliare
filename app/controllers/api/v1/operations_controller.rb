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
            @counters[user_id] = c = { count: 0, reset_at: now + WINDOW.seconds } if now >= c[:reset_at]
            c[:count] += 1
            c[:count] > RATE_LIMIT
          end
        end
      end

      before_action :authorize
      before_action :throttle!

      # POST /api/v1/operations
      def create
        input = OperationInput.new(params, current_user: current_user)
        return render json: input.error, status: :unprocessable_content unless input.error.empty?

        @operation = Operation.new(input.attributes)
        if @operation.save
          render json: operation_json(@operation), status: :created
        else
          render json: @operation.errors, status: :unprocessable_content
        end
      end

      private

      def throttle!
        return unless self.class.throttled?(current_user.id)

        render json: { error: "Too many requests: max 60 per minute per user" }, status: 429
      end

      def operation_json(op)
        op.as_json(
          only: %i[id date note sign amount year month day],
          include: { type: { only: %i[id name] }, user: { only: %i[id name] }, account: { only: %i[id name iban] } }
        )
      end
    end
  end
end
