import type { OperationType } from '../types'

export interface SpendingLimitEntry {
  year: number
  month: number
  amount: number
}

export type SpendingLimit = Record<string, SpendingLimitEntry>

export function limitAmount(spending_limit: SpendingLimit, opDate: string): SpendingLimitEntry | undefined {
  const date = new Date(opDate)
  const checkers = Object.keys(spending_limit)
    .filter((k) => !isNaN(Number(k)))
    .map((k) => spending_limit[k])
    .filter(
      (entry) =>
        entry.year < date.getFullYear() ||
        (entry.year === date.getFullYear() && entry.month <= date.getMonth() + 1),
    )
    .sort((a, b) => (a.year === b.year ? b.month - a.month : b.year - a.year))
  return checkers[0]
}

export function effectiveRoof(
  type: Pick<OperationType, 'spending_roof' | 'spending_limit'>,
  dateStr: string,
): number | null {
  const entry = type.spending_limit ? limitAmount(type.spending_limit, dateStr) : undefined
  if (entry) return entry.amount
  return type.spending_roof ?? null
}
