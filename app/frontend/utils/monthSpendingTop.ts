import type { Operation } from '../types'
import { effectiveRoof } from './spendingLimit'

export interface MonthSpendingEntry {
  typeId: number
  typeName: string
  total: number
  yearAvg: number
  roof: number | null
  overAmount: number | null
  overPct: number | null
}

export interface SpendingTop {
  topAbsolute: MonthSpendingEntry[]
  topOverAmount: MonthSpendingEntry[]
  topOverPct: MonthSpendingEntry[]
}

export type MonthSpendingTop = SpendingTop

function sumExpensesByType(ops: Operation[]): Map<string, { typeId: number; type: Operation['type']; total: number }> {
  const groups = new Map<string, { typeId: number; type: Operation['type']; total: number }>()
  for (const o of ops) {
    if (o.sign !== '-') continue
    const key = o.type.name
    const g = groups.get(key) ?? { typeId: o.type.id, type: o.type, total: 0 }
    g.total += o.amount
    groups.set(key, g)
  }
  return groups
}

function topLists(entries: MonthSpendingEntry[], limit: number): SpendingTop {
  const topAbsolute = [...entries].sort((a, b) => b.total - a.total).slice(0, limit)
  const over = entries.filter((e) => e.overAmount !== null)
  // fill the remaining slots with roofed categories closest to the roof
  const near = entries
    .filter((e) => e.overAmount === null && e.roof !== null && e.roof > 0)
    .sort((a, b) => a.roof! - a.total - (b.roof! - b.total))
  const topOverAmount = [...over.sort((a, b) => (b.overAmount ?? 0) - (a.overAmount ?? 0)), ...near].slice(0, limit)
  const topOverPct = [
    ...over.sort((a, b) => (b.overPct ?? 0) - (a.overPct ?? 0)),
    ...[...near].sort((a, b) => b.total / b.roof! - a.total / a.roof!),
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

  const keys = new Set([...monthGroups.keys(), ...yearGroups.keys()])
  const entries: MonthSpendingEntry[] = [...keys].map((key) => {
    const m = monthGroups.get(key)
    const y = yearGroups.get(key)
    const type = m?.type ?? y!.type
    const total = m?.total ?? 0
    const yearAvg = (y?.total ?? 0) / 12
    const roof = effectiveRoof(type, refDate)
    const over = roof !== null && total > roof
    return {
      typeId: m?.typeId ?? y!.typeId,
      typeName: key,
      total,
      yearAvg,
      roof,
      overAmount: over ? total - roof : null,
      overPct: over && roof > 0 ? ((total - roof) / roof) * 100 : null,
    }
  })
  return topLists(entries, limit)
}

function buildYearEntries(yearOps: Operation[], refDate: string): MonthSpendingEntry[] {
  const groups = sumExpensesByType(yearOps)
  return [...groups.entries()].map(([name, g]) => {
    const roof = effectiveRoof(g.type, refDate)
    const yearTotal = g.total
    const over = roof !== null && yearTotal > roof * 12
    return {
      typeId: g.typeId,
      typeName: name,
      total: yearTotal,
      yearAvg: yearTotal,
      roof,
      overAmount: over ? yearTotal - roof * 12 : null,
      overPct: over && roof > 0 ? ((yearTotal - roof * 12) / (roof * 12)) * 100 : null,
    }
  })
}

export function yearSpendingTop(yearOps: Operation[], refDate: string, limit = 5): SpendingTop {
  return topLists(buildYearEntries(yearOps, refDate), limit)
}

export function yearAllCategories(yearOps: Operation[], refDate: string): MonthSpendingEntry[] {
  return buildYearEntries(yearOps, refDate).sort((a, b) => b.total - a.total)
}

export function yearOpsForType(yearOps: Operation[], typeId: number): Operation[] {
  return yearOps
    .filter((o) => o.type_id === typeId)
    .sort((a, b) => b.date.localeCompare(a.date) || b.id - a.id)
}
