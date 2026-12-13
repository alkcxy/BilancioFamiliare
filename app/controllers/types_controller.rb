class TypesController < ApplicationController
  before_action :authorize
  before_action :set_type, only: %i[show edit update destroy]
  before_action :types_list, only: %i[new create edit update]

  # GET /types.json?page=1&per_page=30
  def index
    @types = paginate_list(Type.includes(:master_type).order("name ASC"))
  end

  # GET /types/1.json
  def show; end

  # GET /types/new
  def new
    @type = Type.new
  end

  # GET /types/1/edit
  def edit; end

  # POST /types.json
  def create
    @type = Type.new(type_params)

    respond_to do |format|
      if @type.save
        format.json { render :show, status: :created, location: @type }
      else
        format.json { render json: @type.errors, status: :unprocessable_content }
      end
    end
  end

  # PATCH/PUT /types/1.json
  def update
    respond_to do |format|
      if @type.update(type_params)
        updated_at = Time.now
        @type.operations.update_all(updated_at: updated_at)
        @type.operations.group(:year).select("max(id), year").each do |operation|
          operations = @type.operations.where(year: operation.year).as_json(include: { type: { only: %i[id name spending_roof spending_limit disabled income] }, user: { only: %i[id name] } })
          ActionCable.server.broadcast "operations", { message: operations, method: "update", max: updated_at.to_i, year: operation.year }
        end
        format.json { render :show, status: :ok, location: @type }
      else
        format.json { render json: @type.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /types/1.json
  def destroy
    updated_at = Time.now
    messages = []
    @type.operations.group(:year).select("max(id), year").each do |operation|
      operations = @type.operations.where(year: operation.year).as_json(only: :id)
      messages << { message: operations, method: "destroy", max: updated_at.to_i, year: operation.year }
    end
    affected_years = @type.operations.distinct.pluck(:year)
    @type.destroy
    Operation.last.update(updated_at: updated_at)
    # bump also remaining operations of the affected years: year-scoped cache
    # keys (period_summary?year=...) version on maximum_update(year)
    Operation.where(year: affected_years).update_all(updated_at: updated_at) if affected_years.any?
    messages.each do |message|
      ActionCable.server.broadcast "operations", message
    end
    respond_to do |format|
      format.json { head :no_content }
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_type
    @type = Type.includes(:master_type).find(params[:id])
  end

  # Never trust parameters from the scary internet, only allow the white list through.
  def type_params
    permitted = params.require(:type).permit(:name, :description, :master_type_id, :spending_roof, :disabled, :income)
    # spending_limit is a free-form JSON column: keep dated entries and legacy keys,
    # and allow clearing it with an explicit empty object
    permitted[:spending_limit] = sanitize_spending_limit(params[:type][:spending_limit]) if params[:type].key?(:spending_limit)
    permitted
  end

  # dated entries must be well-formed; legacy non-numeric keys pass through untouched
  def sanitize_spending_limit(raw)
    return {} unless raw.respond_to?(:to_unsafe_h)

    raw.to_unsafe_h.each_with_object({}) do |(key, value), out|
      entry = value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h : value
      if key.to_s.match?(/\A\d+\z/) && entry.is_a?(Hash)
        year = entry["year"].to_i
        month = entry["month"].to_i
        amount = entry["amount"]
        out[key] = { "year" => year, "month" => month, "amount" => amount } if year.positive? && month.between?(1, 12) && amount.is_a?(Numeric)
      else
        out[key] = entry
      end
    end
  end

  def types_list
    @types = Type.order("name ASC").includes(:master_type)
  end
end
