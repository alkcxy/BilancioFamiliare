import type { OperationType } from '../types'

export interface SpendingLimitEntry {
  year: number
  month: number
  amount: number
}

export type SpendingLimit = Record<string, SpendingLimitEntry>

const NUMERIC_KEY = /^\d+$/

export function isValidLimitEntry(e: SpendingLimitEntry | undefined | null): e is SpendingLimitEntry {
  return (
    !!e &&
    Number.isInteger(e.year) &&
    e.year > 0 &&
    Number.isInteger(e.month) &&
    e.month >= 1 &&
    e.month <= 12 &&
    typeof e.amount === 'number' &&
    Number.isFinite(e.amount)
  )
}

// parse 'YYYY-MM-DD' without Date, so the result does not depend on the local timezone
function parseYearMonth(dateStr: string): { year: number; month: number } | null {
  const m = /^(\d{4})-(\d{2})-\d{2}/.exec(dateStr)
  if (!m) return null
  return { year: Number(m[1]), month: Number(m[2]) }
}

export function limitAmount(spending_limit: SpendingLimit, opDate: string): SpendingLimitEntry | undefined {
  const ref = parseYearMonth(opDate)
  if (!ref) return undefined
  return Object.keys(spending_limit)
    .filter((k) => NUMERIC_KEY.test(k))
    .map((k) => spending_limit[k])
    .filter(
      (entry) =>
        isValidLimitEntry(entry) &&
        (entry.year < ref.year || (entry.year === ref.year && entry.month <= ref.month)),
    )
    .sort((a, b) => (a.year === b.year ? b.month - a.month : b.year - a.year))[0]
}

export function effectiveRoof(
  type: Pick<OperationType, 'spending_roof' | 'spending_limit'>,
  dateStr: string,
): number | null {
  const entry = effectiveRoofEntry(type, dateStr)
  return entry ? entry.amount : null
}

// like effectiveRoof but also returns when the winning entry starts ("YYYY-MM"),
// null when the plain spending_roof applies
export function effectiveRoofEntry(
  type: Pick<OperationType, 'spending_roof' | 'spending_limit'>,
  dateStr: string,
): { amount: number; from: string | null } | null {
  const entry = type.spending_limit ? limitAmount(type.spending_limit, dateStr) : undefined
  if (entry) {
    return { amount: entry.amount, from: `${entry.year}-${String(entry.month).padStart(2, '0')}` }
  }
  return type.spending_roof != null ? { amount: type.spending_roof, from: null } : null
}

export function limitJsonToEntries(limit?: SpendingLimit | null): SpendingLimitEntry[] {
  if (!limit) return []
  return Object.keys(limit)
    .filter((k) => NUMERIC_KEY.test(k))
    .map((k) => limit[k])
    .filter(isValidLimitEntry)
    .sort((a, b) => (a.year === b.year ? a.month - b.month : a.year - b.year))
}

// non-numeric keys (legacy metadata) are not editable as rows but must survive a save
export function extractLimitExtras(limit?: SpendingLimit | null): Record<string, unknown> {
  if (!limit) return {}
  const extras: Record<string, unknown> = {}
  for (const k of Object.keys(limit)) {
    if (!NUMERIC_KEY.test(k)) extras[k] = limit[k]
  }
  return extras
}

export function entriesToLimitJson(
  entries: SpendingLimitEntry[],
  extras: Record<string, unknown> = {},
): SpendingLimit | undefined {
  const clean = entries.filter((e) => isValidLimitEntry(e) && e.amount >= 0)
  const out: SpendingLimit = { ...extras } as SpendingLimit
  clean.forEach((e, i) => {
    out[String(i + 1)] = { year: e.year, month: e.month, amount: e.amount }
  })
  return Object.keys(out).length ? out : undefined
}

export function validateLimitEntries(entries: SpendingLimitEntry[]): string[] {
  const errors: string[] = []
  const seen = new Set<string>()
  for (const e of entries) {
    if (typeof e.amount !== 'number' || !(e.amount >= 0)) errors.push("Ogni voce deve avere un importo maggiore o uguale a zero.")
    if (!(Number.isInteger(e.year) && e.year >= 2000 && e.year <= 9999))
      errors.push('Ogni voce deve avere un anno valido (2000-9999).')
    if (!(e.month >= 1 && e.month <= 12)) errors.push('Ogni voce deve avere un mese tra 1 e 12.')
    const key = `${e.year}-${e.month}`
    if (seen.has(key)) errors.push(`Voce duplicata per ${e.month}/${e.year}.`)
    seen.add(key)
  }
  return [...new Set(errors)]
}
