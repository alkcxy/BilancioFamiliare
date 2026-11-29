# == Schema Information
#
# Table name: operations
#
#  id         :integer          not null, primary key
#  note       :string
#  sign       :string           not null
#  amount     :decimal(12, 2)   not null
#  type_id    :integer          not null
#  user_id    :integer          not null
#  date       :date             not null
#  year       :integer          not null
#  month      :integer          not null
#  day        :integer          not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#

class Operation < ApplicationRecord
  include Repeatable
  set_start_date :date
  belongs_to :type, touch: true
  belongs_to :user, touch: true

  validates :note, length: { maximum: 4000 }, presence: false
  validates :sign, presence: true
  validates :amount, presence: true
  validates :type_id, presence: true
  validates :user_id, presence: true
  validates :date, presence: true

  scope :by_month_and_sign, lambda { |year, month, sign| by_month(year, month).joins(:type, :user).where(sign: sign).order("types.name ASC, users.name ASC, operations.day ASC") }

  scope :by_month, lambda { |year, month| where(year: year, month: month) }

  scope :tot_operations_per_type_per_year, lambda { | year| select("*, sum(amount) sum_amount, master_types_types.name types_name").joins(:type).merge(Type.joins(:master_type)).order("master_types_types.name ASC").group("master_types_types.id").where(year: year) }

  def self.maximum_update(year)
    if year.blank?
      Operation.maximum(:updated_at)
    else
      Operation.where(year: year).maximum(:updated_at)
    end
  end

  def self.spending_vs_income(today = Date.current)
    income_12m = where(sign: '+').where('date > ? AND date <= ?', today - 12.months, today).sum(:amount)
    avg_monthly_income = (income_12m / 12.0).round(2)

    last_month_date = today.beginning_of_month - 1.day
    last_month_total = by_month(last_month_date.year, last_month_date.month).where(sign: '-').sum(:amount)

    cy_income = where(sign: '+', year: today.year).sum(:amount)
    cy_total = where(sign: '-', year: today.year).sum(:amount)

    {
      avg_monthly_income_12m: avg_monthly_income.to_f,
      last_month: {
        year: last_month_date.year,
        month: last_month_date.month,
        income_ref: avg_monthly_income.to_f,
        total_spending: last_month_total.to_f,
        over: last_month_total.round(2) > avg_monthly_income,
        by_type: spending_by_type(by_month(last_month_date.year, last_month_date.month).where(sign: '-')),
      },
      current_year: {
        year: today.year,
        income: cy_income.to_f,
        total_spending: cy_total.to_f,
        over: cy_total.round(2) > cy_income.round(2),
        by_type: spending_by_type(where(sign: '-', year: today.year)),
      },
      limits: limits_vs_income(today, avg_monthly_income),
    }
  end

  def self.limits_vs_income(today, avg_monthly_income)
    by_type = Type.where('master_type_id = types.id').filter_map do |t|
      avg = monthly_limit_avg_for_year(t, today.year)
      avg > 0 ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
    end.sort_by { |row| -row[:amount] }
    total = by_type.sum(0.0) { |row| row[:amount] }.round(2)
    {
      year: today.year,
      income_ref: avg_monthly_income.to_f,
      total_limit: total,
      over: total > avg_monthly_income,
      by_type: by_type,
    }
  end

  def self.monthly_limit_avg_for_year(type, year)
    raw = type.spending_limit
    raw_entries = raw.is_a?(Array) ? raw : (raw.is_a?(Hash) ? raw.values : [])
    entries = raw_entries.filter_map do |e|
      next unless e.is_a?(Hash)
      y = e['year'] || e[:year]
      m = e['month'] || e[:month]
      a = e['amount'] || e[:amount]
      next unless y.is_a?(Numeric) && m.is_a?(Numeric) && a.is_a?(Numeric)
      next unless m.to_i.between?(1, 12) && y.to_i >= 2000
      { year: y.to_i, month: m.to_i, amount: a.to_f }
    end
    total = (1..12).sum do |m|
      e = entries.select { |x| x[:year] < year || (x[:year] == year && x[:month] <= m) }
                 .max_by { |x| [x[:year], x[:month]] }
      (e ? e[:amount] : type.spending_roof).to_f
    end
    (total / 12).round(2)
  end

  def self.spending_by_type(relation)
    sums = relation.joins(:type).group('types.master_type_id').sum(:amount)
    names = Type.where(id: sums.keys).index_by(&:id)
    sums.map { |master_id, amount| { type_id: master_id, name: names[master_id]&.name || 'Altro', amount: amount.to_f } }
      .sort_by { |row| -row[:amount] }
  end

  before_save do
     self.year = date.year
     self.month = date.month
     self.day = date.day
   end
end
