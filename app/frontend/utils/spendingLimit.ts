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

export function limitJsonToEntries(limit?: SpendingLimit | null): SpendingLimitEntry[] {
  if (!limit) return []
  return Object.keys(limit)
    .filter((k) => !isNaN(Number(k)))
    .map((k) => limit[k])
    .sort((a, b) => (a.year === b.year ? a.month - b.month : a.year - b.year))
}

export function entriesToLimitJson(entries: SpendingLimitEntry[]): SpendingLimit | undefined {
  const clean = entries.filter((e) => e.amount > 0 && e.year > 0 && e.month >= 1 && e.month <= 12)
  if (!clean.length) return undefined
  const out: SpendingLimit = {}
  clean.forEach((e, i) => {
    out[String(i + 1)] = { year: e.year, month: e.month, amount: e.amount }
  })
  return out
}

export function validateLimitEntries(entries: SpendingLimitEntry[]): string[] {
  const errors: string[] = []
  const seen = new Set<string>()
  for (const e of entries) {
    if (!(e.amount > 0)) errors.push('Ogni voce deve avere un importo maggiore di zero.')
    if (!(e.year > 0)) errors.push('Ogni voce deve avere un anno valido.')
    if (!(e.month >= 1 && e.month <= 12)) errors.push('Ogni voce deve avere un mese tra 1 e 12.')
    const key = `${e.year}-${e.month}`
    if (seen.has(key)) errors.push(`Voce duplicata per ${e.month}/${e.year}.`)
    seen.add(key)
  }
  return [...new Set(errors)]
}
