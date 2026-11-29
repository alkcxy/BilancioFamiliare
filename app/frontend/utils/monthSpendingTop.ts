import type { Operation } from '../types'
import { effectiveRoof } from './spendingLimit'

export interface MonthSpendingEntry {
  typeId: number
  typeName: string
  total: number
  roof: number | null
  overAmount: number | null
  overPct: number | null
}

export interface MonthSpendingTop {
  topAbsolute: MonthSpendingEntry[]
  topOverAmount: MonthSpendingEntry[]
  topOverPct: MonthSpendingEntry[]
}

export function monthSpendingTop(operations: Operation[], refDate: string, limit = 5): MonthSpendingTop {
  const groups = new Map<string, { typeId: number; typeName: string; type: Operation['type']; total: number }>()
  for (const o of operations) {
    if (o.sign !== '-') continue
    const key = o.type.name
    const g = groups.get(key) ?? { typeId: o.type.id, typeName: o.type.name, type: o.type, total: 0 }
    g.total += o.amount
    groups.set(key, g)
  }

  const entries: MonthSpendingEntry[] = [...groups.values()].map((g) => {
    const roof = effectiveRoof(g.type, refDate)
    const over = roof !== null && g.total > roof
    return {
      typeId: g.typeId,
      typeName: g.typeName,
      total: g.total,
      roof,
      overAmount: over ? g.total - roof : null,
      overPct: over && roof > 0 ? ((g.total - roof) / roof) * 100 : null,
    }
  })

  const topAbsolute = [...entries].sort((a, b) => b.total - a.total).slice(0, limit)
  const withOver = entries.filter((e) => e.overAmount !== null)
  const topOverAmount = [...withOver].sort((a, b) => (b.overAmount ?? 0) - (a.overAmount ?? 0)).slice(0, limit)
  const topOverPct = [...withOver].sort((a, b) => (b.overPct ?? 0) - (a.overPct ?? 0)).slice(0, limit)
  return { topAbsolute, topOverAmount, topOverPct }
}
