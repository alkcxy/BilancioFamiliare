export interface OperationType {
  id: number
  name: string
  disabled?: boolean
  income?: boolean
  spending_roof?: number
  spending_limit?: Record<string, { year: number; month: number; amount: number }>
}

export interface OperationUser {
  id: number
  name: string
}

export interface OperationAccount {
  id: number
  name: string
  iban: string | null
  kind?: AccountKind
  cash?: boolean
  description?: string | null
}

// Cash direction computed by the backend (Movement.direction_of): income is
// money entering from null, cost is money leaving toward null, invested is
// spendable toward an investment account, disinvested the way back, internal
// any flow between own accounts that crosses no perimeter.
export type Direction = 'income' | 'cost' | 'invested' | 'disinvested' | 'internal'

// recurrence group emitted by the shared jbuilder partial on the detail pages
// of both facades; sign is null on transfer occurrences
export interface RecurrenceGroup {
  master_id: number
  master_date: string
  siblings: { id: number; date: string; amount: number; sign: '+' | '-' | null }[]
  planned: { date: string; amount: number; sign: '+' | '-' | null }[]
  suppressed: string[]
}

export interface Operation {
  id: number
  note: string
  sign: '+' | '-'
  amount: number
  // net signed amount computed by the backend (Movement.signed_amount):
  // costs positive, refunds negative, internal giroconti zero
  signed_amount: number
  direction: Direction
  type_id: number
  user_id: number
  account_id: number | null
  account?: OperationAccount | null
  date: string
  year: number
  month: number
  day: number
  type: OperationType
  user: OperationUser
  created_at: number
  updated_at: number
  url: string
  planned?: boolean
  master_id?: number | null
  // recurrence rule id on planned rows, for the link to the rule edit page
  rule_id?: number | null
  source_operation_id?: number | null
  repeat?: number
  interval_repeat?: number
  type_repeat?: string
  week_repeat?: string
  wday_repeat?: string
  day_of_month_repeat?: string
  last_date_repeat?: string
  suppressed?: string[]
  realized?: { id: number; date: string }[]
  recurrence?: RecurrenceGroup
  from_account?: { id: number; name: string; kind: AccountKind } | null
  to_account?: { id: number; name: string; kind: AccountKind } | null
  adjustment?: boolean
}

export interface PlannedEntry {
  id: null
  master_id: number
  planned: true
  date: string
  year: number
  month: number
  day: number
  amount: number
  sign: '+' | '-'
  type_id: number
  note: string | null
}

export interface MaxEntry {
  year: number
  max: number
  id?: number
}

export interface SpendingSegment {
  type_id: number
  name: string
  amount: number
}

export interface SpendingVsIncome {
  avg_monthly_income_12m: number
  current_month: {
    year: number
    month: number
    income_ref: number
    total_spending: number
    over: boolean
    by_type: SpendingSegment[]
    planned_total: number
    planned: PlannedEntry[]
  }
  current_year: {
    year: number
    income: number
    total_spending: number
    over: boolean
    by_type: SpendingSegment[]
  }
  limits: {
    year: number
    income_ref: number
    total_limit: number
    over: boolean
    by_type: SpendingSegment[]
  }
  current_year_by_user: { user_id: number; name: string | null; amount: number }[]
}

export const ACCOUNT_KINDS = ['bank', 'cash', 'investment'] as const
export type AccountKind = (typeof ACCOUNT_KINDS)[number]

export interface Account {
  id: number
  name: string
  iban: string | null
  kind: AccountKind
  allow_negative: boolean
  opening_balance: number
  opening_date: string
  user_id: number | null
  user?: { id: number; name: string } | null
  balance?: number
  last_activity_at?: string | null
  description: string | null
  created_at: string
  updated_at: string
  url: string
}

export interface Transfer {
  id: number
  from_account_id: number | null
  to_account_id: number | null
  type_id: number | null
  adjustment: boolean
  amount: number
  date: string
  year: number
  month: number
  day: number
  note: string | null
  from_account: { id: number; name: string; kind: AccountKind } | null
  to_account: { id: number; name: string; kind: AccountKind } | null
  user: { id: number; name: string } | null
  type?: { id: number; name: string } | null
  source_movement_id?: number | null
  created_at: string
  updated_at: string
  repeat?: number
  interval_repeat?: number | null
  type_repeat?: string
  week_repeat?: string
  wday_repeat?: string
  day_of_month_repeat?: string
  last_date_repeat?: string
  suppressed?: string[]
  realized?: { id: number; date: string }[]
  sign?: '+' | '-' | null
  recurrence?: RecurrenceGroup
}

export interface CalendarTransfer {
  id: number | null
  date: string
  year: number
  month: number
  day: number
  amount: number
  note: string | null
  adjustment: boolean
  sign?: string | null
  direction: Direction
  // net signed amount computed by the backend (Movement.signed_amount):
  // costs positive, refunds negative, internal giroconti zero
  signed_amount: number
  from_account: { id: number; name: string; kind: AccountKind } | null
  to_account: { id: number; name: string; kind: AccountKind } | null
  user?: { id: number; name: string } | null
  type?: { id: number; name: string } | null
  planned?: boolean
  master_id?: number
  rule_id?: number
}

export interface AccountSummaryRow {
  id: number
  name: string
  kind: AccountKind
  balance: number
  last_activity_at?: string | null
}

export interface AccountSummary {
  accounts: AccountSummaryRow[]
  total_balance: number
  cash_balance: number
  totals_by_kind: Record<AccountKind, number>
}

export interface AccountMovement {
  kind: 'operation' | 'transfer' | 'adjustment'
  id: number
  date: string
  amount: number
  sign: '+' | '-'
  note: string | null
  type_name?: string | null
}

export interface FlowsBetweenRow {
  from_id: number
  from_name: string
  to_id: number
  to_name: string
  amount: number
}

export interface FlowsPerAccountRow {
  account_id: number
  name: string
  kind: AccountKind
  balance: number
  in: number
  out: number
}

export interface AccountFlows {
  year: number
  month: number | null
  years: number[]
  between_accounts: FlowsBetweenRow[]
  per_account: FlowsPerAccountRow[]
}

export interface PeriodSummary {
  year: number
  month: number | null
  consolidated: boolean
  spending: {
    income_ref: number
    total_spending: number
    over: boolean
    by_type: SpendingSegment[]
    planned_total: number
    planned_by_type: SpendingSegment[]
    planned: PlannedEntry[]
  }
  limits: {
    year: number
    income_ref: number
    total_limit: number
    over: boolean
    by_type: SpendingSegment[]
  }
  savings: SavingsSummary
  spending_top: SpendingTopSection
  income_by_user: { user_id: number; name: string | null; amount: number }[]
}

export interface SavingsRow {
  type_id: number
  name: string
  limit: number
  spent: number
  saved: number
  pct: number
}

export interface SavingsSummary {
  rows: SavingsRow[]
  altro: SavingsRow | null
  total_limit: number
  total_spent: number
  variance: number
  over: boolean
}

export interface MonthSpendingEntry {
  type_id: number
  type_name: string
  total: number
  year_avg: number
  roof: number | null
  base: number | null
  over_amount: number | null
  over_pct: number | null
  roof_from: string | null
  disabled: boolean
}

export interface SpendingTop {
  top_absolute: MonthSpendingEntry[]
  top_over_amount: MonthSpendingEntry[]
  top_over_pct: MonthSpendingEntry[]
}

export interface SpendingTopSection {
  month: SpendingTop | null
  year: SpendingTop
  year_with_roof: MonthSpendingEntry[]
  year_no_roof: MonthSpendingEntry[]
}

export interface ChartDatasets {
  per_year: { labels: string[]; datasets: { label: string; data: number[]; background_color: string }[] }
  per_day_by_sign: { cat: string; data: { labels: string[]; datasets: { label: string; data: number[]; background_color: string[] }[] } }[]
  per_month_by_sign: { cat: string; by_year: { year: string; data: { labels: string[]; datasets: { label: string; data: number[]; background_color: string }[] } }[] }[]
  per_day: { labels: string[]; datasets: { label: string; data: number[]; background_color: string }[] } | null
  saldo_today: number
}

export interface SpendingLimitStatus {
  cap: 1 | 0 | null
  total_month: number
  avg_month: number
  limit: { amount: number; from: string } | null
  roof: number | null
  direction: Direction
}

export interface CablePayload {
  method: 'create' | 'update' | 'destroy'
  message: (Operation & { has_recurrence_rule?: boolean }) | (Operation & { has_recurrence_rule?: boolean })[]
  year: number
  max: number
}

export interface Type {
  id: number
  name: string
  description: string | null
  master_type_id: number | null
  disabled?: boolean
  income?: boolean
  spending_roof?: number
  spending_limit?: Record<string, { year: number; month: number; amount: number }>
  master_type: Type | null
  created_at: string
  updated_at: string
  url: string
}

export interface User {
  id: number
  name: string
  email: string
  blocked: boolean
  created_at: string
  updated_at: string
  url: string
}

export interface ApiToken {
  id: number
  name: string
  scopes: string[]
  last_used_at: string | null
  revoked_at: string | null
  expires_at: string | null
  created_at: string
}

export interface ListPage<T> {
  items: T[]
  page: number
  per_page: number
  total: number
}

export interface ForecastTypeEntry {
  type_id: number
  name: string
  amount: number
  average: number
  recurrence: number
}

export interface ForecastExtraEntry {
  key: string
  name: string
  amount: number
  average: number
  recurrence: number
}

export interface ForecastMonth {
  year: number
  month: number
  total: number
  recurrences: number
  averages: number
  by_type: ForecastTypeEntry[]
  extra?: { spending: ForecastExtraEntry[]; income: ForecastExtraEntry[] }
  income: number
  income_recurrences: number
  income_averages: number
  balance: number
  over: boolean
}

export interface Forecast {
  today: string
  avg_monthly_income_12m: number
  avg_monthly_income_forecast: number
  income_forecast_12m: number
  months: ForecastMonth[]
  total_forecast_12m: number
  avg_monthly_forecast: number
  balance_12m: number
  over: boolean
}

// one row of the recurrences index: the rule with its master movement, the
// server-computed summary and the planned occurrences within the horizon
export interface RecurrenceMaster {
  id: number
  date: string
  amount: number
  note: string | null
  direction: Direction
  type: { id: number; name: string } | null
  from_account: { id: number; name: string } | null
  to_account: { id: number; name: string } | null
  user: { id: number; name: string } | null
}

export interface RecurrenceRow {
  id: number
  active: boolean
  kind: 'operation' | 'transfer'
  master: RecurrenceMaster
  summary: string | null
  // rule override for future occurrences, null when they inherit the master amount
  amount_override: number | null
  effective_amount: number | null
  next_occurrence: string | null
  end_date: string | null
  suppressed: string[]
  planned: { date: string; suppressed: boolean }[]
  // same group the movement detail pages emit, null on inactive rules
  recurrence: RecurrenceGroup | null
}
