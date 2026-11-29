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
    avg_monthly_income = (where(sign: '+').where('date >= ?', today - 12.months).sum(:amount) / 12.0).round(2)

    last_month_date = today.beginning_of_month - 1.day
    last_month = by_month(last_month_date.year, last_month_date.month).where(sign: '-')
    current_year_spending = where(sign: '-', year: today.year)

    {
      avg_monthly_income_12m: avg_monthly_income.to_f,
      last_month: {
        year: last_month_date.year,
        month: last_month_date.month,
        income_ref: avg_monthly_income.to_f,
        total_spending: last_month.sum(:amount).to_f,
        over: last_month.sum(:amount) > avg_monthly_income,
        by_type: spending_by_type(last_month),
      },
      current_year: {
        year: today.year,
        income: where(sign: '+', year: today.year).sum(:amount).to_f,
        total_spending: current_year_spending.sum(:amount).to_f,
        over: current_year_spending.sum(:amount) > where(sign: '+', year: today.year).sum(:amount),
        by_type: spending_by_type(current_year_spending),
      },
      limits: limits_vs_income(today, avg_monthly_income),
    }
  end

  def self.limits_vs_income(today, avg_monthly_income)
    by_type = Type.all.filter_map do |t|
      avg = monthly_limit_avg_for_year(t, today.year)
      avg > 0 ? { type_id: t.id, name: t.name, amount: avg.to_f } : nil
    end.sort_by { |row| -row[:amount] }
    total = by_type.sum { |row| row[:amount] }.round(2)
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
    raw_entries = raw.is_a?(Array) ? raw : (raw || {}).values
    entries = raw_entries.filter_map do |e|
      next unless e.is_a?(Hash)
      y = e['year'] || e[:year]
      m = e['month'] || e[:month]
      a = e['amount'] || e[:amount]
      { year: y.to_i, month: m.to_i, amount: a.to_f } if y && m && a
    end
    total = (1..12).sum do |m|
      e = entries.select { |x| x[:year] < year || (x[:year] == year && x[:month] <= m) }
                 .max_by { |x| [x[:year], x[:month]] }
      (e ? e[:amount] : type.spending_roof).to_f
    end
    (total / 12).round(2)
  end

  def self.spending_by_type(relation)
    sums = relation.joins(:type).group('types.id').sum(:amount)
    names = Type.where(id: sums.keys).index_by(&:id)
    sums.map { |type_id, amount| { type_id: type_id, name: names[type_id]&.name, amount: amount.to_f } }
      .sort_by { |row| -row[:amount] }
  end

  before_save do
     self.year = date.year
     self.month = date.month
     self.day = date.day
   end
end
