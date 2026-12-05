import type { Operation, OperationType } from '../types'
import { limitJsonToEntries } from './spendingLimit'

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
  totalLimit: number
  totalSpent: number
  variance: number
  over: boolean
}

const round2 = (n: number) => Math.round(n * 100) / 100
const TOP_N = 5

// effective monthly limit for a (year, month): latest spending_limit entry
// valid from its (year, month) onward, spending_roof as fallback. Same entry
// selection as monthlyLimitAvgForYear in periodSummary.ts.
export function monthlyLimit(
  type: Pick<OperationType, 'spending_roof' | 'spending_limit'>,
  year: number,
  month: number,
): number | null {
  const entries = limitJsonToEntries(type.spending_limit)
  const e = entries.filter((x) => x.year < year || (x.year === year && x.month <= month)).pop()
  if (e) return e.amount
  return type.spending_roof != null ? type.spending_roof : null
}

// yearly limit: sum of the 12 effective monthly limits of the year
export function yearlyLimit(type: Pick<OperationType, 'spending_roof' | 'spending_limit'>, year: number): number | null {
  let total = 0
  let found = false
  for (let m = 1; m <= 12; m++) {
    const v = monthlyLimit(type, year, m)
    if (v != null) {
      total += v
      found = true
    }
  }
  return found ? round2(total) : null
}

type LimitSource = Pick<
  OperationType & { master_type_id?: number | null },
  'id' | 'name' | 'disabled' | 'master_type_id' | 'spending_roof' | 'spending_limit'
>

// saved = period limit - net spending, per enabled master category with a
// limit. Operations are booked on leaf (synonym) types, so spending is
// grouped by master type, like the backend summary. Only rows with
// saved > 0 are listed; the totals cover every limited category
// (overspent ones included), so the variance can go negative.
export function savingsVsLimits(ops: Operation[], types: LimitSource[], year: number, month?: number): SavingsSummary {
  const limitOf = (t: LimitSource) => (month === undefined ? yearlyLimit(t, year) : monthlyLimit(t, year, month))
  const typesById = new Map(types.map((t) => [t.id, t]))
  const masterIdOf = (typeId: number) => typesById.get(typeId)?.master_type_id ?? typeId
  const limited = types
    .filter((t) => t.disabled !== true && (t.master_type_id ?? t.id) === t.id)
    .map((t) => ({ id: t.id, name: t.name, limit: limitOf(t) }))
    .filter((x): x is { id: number; name: string; limit: number } => x.limit != null && x.limit > 0)

  // net spending per master type: debits positive, credits negative
  const spentByType = new Map<number, number>()
  for (const o of ops) {
    const delta = o.sign === '-' ? o.amount : -o.amount
    const mid = masterIdOf(o.type_id)
    spentByType.set(mid, (spentByType.get(mid) ?? 0) + delta)
  }

  const savedRows = limited
    .map((x) => {
      const spent = round2(spentByType.get(x.id) ?? 0)
      const saved = round2(x.limit - spent)
      return { type_id: x.id, name: x.name, limit: x.limit, spent, saved, pct: round2((saved / x.limit) * 100) }
    })
    .filter((r) => r.saved > 0)
    .sort((a, b) => b.saved - a.saved || a.name.localeCompare(b.name))

  const rows = savedRows.slice(0, TOP_N)
  const rest = savedRows.slice(TOP_N)
  let altro: SavingsRow | null = null
  if (rest.length) {
    const limit = round2(rest.reduce((a, r) => a + r.limit, 0))
    const spent = round2(rest.reduce((a, r) => a + r.spent, 0))
    const saved = round2(rest.reduce((a, r) => a + r.saved, 0))
    altro = { type_id: -1, name: 'Altro', limit, spent, saved, pct: round2((saved / limit) * 100) }
  }

  const totalLimit = round2(limited.reduce((a, x) => a + x.limit, 0))
  const totalSpent = round2(limited.reduce((a, x) => a + (spentByType.get(x.id) ?? 0), 0))
  const variance = round2(totalLimit - totalSpent)
  return { rows, altro, totalLimit, totalSpent, variance, over: round2(variance) < 0 }
}
