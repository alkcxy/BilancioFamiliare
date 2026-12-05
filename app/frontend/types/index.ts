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

export interface OperationWithdrawal {
  id: number
  date: string
  amount: number
  remaining?: number
}

export interface OperationAccount {
  id: number
  name: string
  kind: string
}

export interface Operation {
  id: number
  note: string
  sign: '+' | '-'
  amount: number
  type_id: number
  user_id: number
  account_id: number | null
  account?: OperationAccount | null
  withdrawal_ids: number[]
  withdrawals?: OperationWithdrawal[]
  date: string
  year: number
  month: number
  day: number
  type: OperationType
  user: OperationUser
  created_at: number
  updated_at: number
  url: string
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
  current_year_by_user: { user_id: number; name: string; amount: number }[]
}

export interface Account {
  id: number
  name: string
  kind: 'bank' | 'card' | 'cash' | 'other'
  created_at: string
  updated_at: string
  url: string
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
  }
  limits: {
    year: number
    income_ref: number
    total_limit: number
    over: boolean
    by_type: SpendingSegment[]
  }
}

export interface CablePayload {
  method: 'create' | 'update' | 'destroy'
  message: Operation | Operation[]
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

export interface WithdrawalOperation {
  id: number
  date: string
  sign: '+' | '-'
  amount: number
  note: string | null
}

export interface ApiToken {
  id: number
  name: string
  scopes: string[]
  last_used_at: string | null
  revoked_at: string | null
  created_at: string
}

export interface Withdrawal {
  id: number
  amount: number
  date: string
  note: string
  year: number
  month: number
  day: number
  user_id: number
  complete: boolean
  archive: boolean
  user: OperationUser
  operations?: WithdrawalOperation[]
  remaining?: number
  created_at: string
  updated_at: string
  url: string
}
