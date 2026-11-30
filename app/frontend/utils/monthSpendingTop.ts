import type { Operation } from '../types'
import { effectiveRoofEntry } from './spendingLimit'

export interface MonthSpendingEntry {
  typeId: number
  typeName: string
  total: number
  yearAvg: number
  roof: number | null // monthly roof, for display
  base: number | null // roof used for the overage comparison (month: monthly, year: sum of the 12 monthly roofs)
  overAmount: number | null
  overPct: number | null
  roofFrom: string | null // "YYYY-MM" from which the effective roof applies (null = plain spending_roof)
  disabled: boolean
}

export interface SpendingTop {
  topAbsolute: MonthSpendingEntry[]
  topOverAmount: MonthSpendingEntry[]
  topOverPct: MonthSpendingEntry[]
}

export type MonthSpendingTop = SpendingTop

function sumExpensesByType(ops: Operation[]): Map<number, { typeId: number; type: Operation['type']; total: number }> {
  const groups = new Map<number, { typeId: number; type: Operation['type']; total: number }>()
  for (const o of ops) {
    if (o.sign !== '-') continue
    const g = groups.get(o.type_id) ?? { typeId: o.type_id, type: o.type, total: 0 }
    g.total += o.amount
    groups.set(o.type_id, g)
  }
  return groups
}

function positiveRoof(r: number | null): number | null {
  // 0 is a valid roof: "do not spend here" — any spending is over
  return r !== null && r >= 0 ? r : null
}

// sum of the effective monthly roof over the whole year, so mid-year limit changes are honored
function yearRoof(type: Operation['type'], year: number): number | null {
  let sum = 0
  let found = false
  for (let m = 1; m <= 12; m++) {
    const r = positiveRoof(effectiveRoofEntry(type, `${year}-${String(m).padStart(2, '0')}-01`)?.amount ?? null)
    if (r !== null) {
      sum += r
      found = true
    }
  }
  return found ? sum : null
}

function topLists(entries: MonthSpendingEntry[], limit: number): SpendingTop {
  const topAbsolute = [...entries].sort((a, b) => b.total - a.total).slice(0, limit)
  const over = entries.filter((e) => e.overAmount !== null)
  // fill the remaining slots with roofed categories closest to the roof
  const near = entries
    .filter((e) => e.overAmount === null && e.base !== null && e.base > 0 && e.total > 0)
    .sort((a, b) => a.base! - a.total - (b.base! - b.total))
  const topOverAmount = [...over.sort((a, b) => (b.overAmount ?? 0) - (a.overAmount ?? 0)), ...near].slice(0, limit)
  const topOverPct = [
    ...over.sort((a, b) => (b.overPct ?? 0) - (a.overPct ?? 0)),
    ...[...near].sort((a, b) => b.total / b.base! - a.total / a.base!),
  ].slice(0, limit)
  return { topAbsolute, topOverAmount, topOverPct }
}

export function monthSpendingTop(
  monthOps: Operation[],
  yearOps: Operation[],
  refDate: string,
  limit = 5,
): SpendingTop {
  const monthGroups = sumExpensesByType(monthOps)
  const yearGroups = sumExpensesByType(yearOps)

  const entries: MonthSpendingEntry[] = [...monthGroups.values()].map((g) => {
    const total = g.total
    const yearAvg = (yearGroups.get(g.typeId)?.total ?? 0) / 12
    const re = effectiveRoofEntry(g.type, refDate)
    const roof = positiveRoof(re?.amount ?? null)
    const over = roof !== null && total > roof
    return {
      typeId: g.typeId,
      typeName: g.type.name,
      total,
      yearAvg,
      roof,
      base: roof,
      overAmount: over ? total - roof : null,
      overPct: over && roof > 0 ? ((total - roof) / roof) * 100 : null,
      roofFrom: re?.from ?? null,
      disabled: g.type.disabled === true,
    }
  })
  return topLists(entries, limit)
}

function buildYearEntries(yearOps: Operation[], year: number, refDate: string): MonthSpendingEntry[] {
  const groups = sumExpensesByType(yearOps)
  return [...groups.values()].map((g) => {
    const yearTotal = g.total
    const re = effectiveRoofEntry(g.type, refDate)
    const roof = positiveRoof(re?.amount ?? null)
    const base = yearRoof(g.type, year)
    const over = base !== null && yearTotal > base
    return {
      typeId: g.typeId,
      typeName: g.type.name,
      total: yearTotal,
      yearAvg: yearTotal,
      roof,
      base,
      overAmount: over ? yearTotal - base : null,
      overPct: over && base > 0 ? ((yearTotal - base) / base) * 100 : null,
      roofFrom: re?.from ?? null,
      disabled: g.type.disabled === true,
    }
  })
}

export function yearSpendingTop(yearOps: Operation[], year: number, refDate: string, limit = 5): SpendingTop {
  return topLists(buildYearEntries(yearOps, year, refDate), limit)
}

// top categories by yearly spend among those without any effective roof (no spending_limit, no spending_roof)
export function yearTopBySpendNoRoof(
  yearOps: Operation[],
  year: number,
  refDate: string,
  limit = 5,
): MonthSpendingEntry[] {
  return buildYearEntries(yearOps, year, refDate)
    .filter((e) => e.roof === null && e.disabled !== true)
    .sort((a, b) => b.total - a.total)
    .slice(0, limit)
}

export function yearOpsForType(yearOps: Operation[], typeId: number): Operation[] {
  return yearOps
    .filter((o) => o.type_id === typeId)
    .sort((a, b) => b.date.localeCompare(a.date) || b.id - a.id)
}
