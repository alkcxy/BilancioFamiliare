import type { Operation, OperationType, SpendingSegment } from '../types'
import { limitJsonToEntries } from './spendingLimit'

export interface PeriodVsIncome {
  incomeRef: number
  totalSpending: number
  over: boolean
  byType: SpendingSegment[]
}

export interface LimitsVsIncome {
  incomeRef: number
  totalLimit: number
  over: boolean
  byType: SpendingSegment[]
}

const round2 = (n: number) => Math.round(n * 100) / 100

// a type with at least one debit is a spending category: credits there are
// refunds, not income (same rule as the backend summary)
export function spendingTypeIds(ops: Operation[]): Set<number> {
  const ids = new Set<number>()
  for (const o of ops) if (o.sign === '-') ids.add(o.type_id)
  return ids
}

function isIncomeOp(o: Operation, spendingIds: Set<number>): boolean {
  return o.sign === '+' && !spendingIds.has(o.type_id)
}

function sumIncome(ops: Operation[], spendingIds: Set<number>): number {
  return ops.reduce((acc, o) => (isIncomeOp(o, spendingIds) ? acc + o.amount : acc), 0)
}

// debits count positive, credits on spending categories count negative
function netSpending(ops: Operation[], spendingIds: Set<number>): number {
  return ops.reduce((acc, o) => {
    if (!spendingIds.has(o.type_id)) return acc
    return o.sign === '-' ? acc + o.amount : acc - o.amount
  }, 0)
}

function spendingByType(ops: Operation[], spendingIds: Set<number>): SpendingSegment[] {
  const sums = new Map<number, SpendingSegment>()
  for (const o of ops) {
    if (!spendingIds.has(o.type_id)) continue
    const delta = o.sign === '-' ? o.amount : -o.amount
    const cur = sums.get(o.type_id) ?? { type_id: o.type_id, name: o.type.name, amount: 0 }
    cur.amount += delta
    sums.set(o.type_id, cur)
  }
  return [...sums.values()].sort((a, b) => b.amount - a.amount)
}

// average monthly income over the 12 months ending at (year, month), inclusive
export function avgMonthlyIncome12m(ops: Operation[], year: number, month: number): number {
  const end = year * 12 + month
  const start = end - 11
  const spendingIds = spendingTypeIds(ops)
  const sum = ops.reduce((acc, o) => {
    const idx = o.year * 12 + o.month
    return isIncomeOp(o, spendingIds) && idx >= start && idx <= end ? acc + o.amount : acc
  }, 0)
  return round2(sum / 12)
}

// a year is consolidated when it is fully in the past
export function isConsolidatedYear(year: number, today = new Date()): boolean {
  return year < today.getFullYear()
}

// end of the trailing 12-month window: the current month when it already
// has income booked, otherwise last month (a partial month without income
// would lower the average)
function trailing12mEnd(ops: Operation[], today: Date): { year: number; month: number } {
  const cy = today.getFullYear()
  const cm = today.getMonth() + 1
  const spendingIds = spendingTypeIds(ops)
  const currentHasIncome = ops.some((o) => o.year === cy && o.month === cm && isIncomeOp(o, spendingIds))
  if (currentHasIncome) return { year: cy, month: cm }
  if (cm === 1) return { year: cy - 1, month: 12 }
  return { year: cy, month: cm - 1 }
}

// Income reference for a yearly context: consolidated years use the average
// over the 12 months of that year; the current and future years use the
// trailing 12 months (see trailing12mEnd).
export function yearIncomeRef(yearOps: Operation[], windowOps: Operation[], year: number, today = new Date()): number {
  if (isConsolidatedYear(year, today)) {
    return round2(sumIncome(yearOps, spendingTypeIds(yearOps)) / 12)
  }
  const end = trailing12mEnd(windowOps, today)
  return avgMonthlyIncome12m(windowOps, end.year, end.month)
}

export function monthVsAvgIncome(
  monthOps: Operation[],
  windowOps: Operation[],
  year: number,
  month: number,
  today = new Date(),
): PeriodVsIncome {
  const spendingIds = spendingTypeIds([...monthOps, ...windowOps])
  const totalSpending = netSpending(monthOps, spendingIds)
  const yearOps = windowOps.filter((o) => o.year === year)
  const incomeRef = yearIncomeRef(yearOps, windowOps, year, today)
  return {
    incomeRef,
    totalSpending,
    over: round2(totalSpending) > incomeRef,
    byType: spendingByType(monthOps, spendingIds),
  }
}

export function yearVsIncome(yearOps: Operation[]): PeriodVsIncome {
  const spendingIds = spendingTypeIds(yearOps)
  const totalSpending = netSpending(yearOps, spendingIds)
  const income = sumIncome(yearOps, spendingIds)
  return {
    incomeRef: income,
    totalSpending,
    over: round2(totalSpending) > round2(income),
    byType: spendingByType(yearOps, spendingIds),
  }
}

// average monthly limit over the 12 months of the year, honoring mid-year
// limit changes and falling back to spending_roof (same rule as the backend)
export function monthlyLimitAvgForYear(
  type: Pick<OperationType, 'spending_roof' | 'spending_limit'>,
  year: number,
): number {
  const entries = limitJsonToEntries(type.spending_limit)
  let total = 0
  for (let m = 1; m <= 12; m++) {
    const e = entries.filter((x) => x.year < year || (x.year === year && x.month <= m)).pop()
    total += e ? e.amount : (type.spending_roof ?? 0)
  }
  return round2(total / 12)
}

export function limitsVsIncome(
  yearOps: Operation[],
  year: number,
  windowOps: Operation[] = yearOps,
  today = new Date(),
  types?: Operation['type'][],
): LimitsVsIncome {
  const spendingIds = spendingTypeIds(yearOps)
  const incomeRef = yearIncomeRef(yearOps, windowOps, year, today)
  const source =
    types ?? [...new Map(yearOps.map((o) => [o.type_id, o.type] as const)).values()]
  // only active types with real spending (a debit) in the period count toward limits
  const spentTypeIds = new Set(yearOps.filter((o) => o.sign === '-').map((o) => o.type_id))
  const byType = source
    .filter((t) => t.disabled !== true && spentTypeIds.has(t.id))
    .map((t) => ({ type_id: t.id, name: t.name, amount: monthlyLimitAvgForYear(t, year) }))
    .filter((s) => s.amount > 0)
    .sort((a, b) => b.amount - a.amount)
  const totalLimit = round2(byType.reduce((acc, s) => acc + s.amount, 0))
  return { incomeRef, totalLimit, over: totalLimit > incomeRef, byType }
}
