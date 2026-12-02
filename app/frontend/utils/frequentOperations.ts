import type { Operation } from '../types'

export interface FrequentOperation {
  key: string
  count: number
  lastDate: string
  sign: '+' | '-'
  amount: number
  note: string
  typeId: number
  typeName: string
  userId: number
  userName: string
}

export const FREQUENT_LIMIT = 5

function localToday(): string {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

export function frequentOperations(
  ops: Operation[],
  limit = FREQUENT_LIMIT,
  today = localToday(),
): FrequentOperation[] {
  const groups = new Map<string, FrequentOperation>()
  const futureCount = new Map<string, number>()
  for (const op of ops) {
    const key = [op.sign, op.type_id, op.user_id].join('|')
    if (op.date > today) futureCount.set(key, (futureCount.get(key) ?? 0) + 1)
    const note = (op.note ?? '').trim()
    const existing = groups.get(key)
    if (existing) {
      existing.count += 1
      // most recent occurrence wins; on equal dates the last one seen wins
      if (op.date >= existing.lastDate) {
        existing.lastDate = op.date
        existing.amount = op.amount
        existing.note = note
      }
    } else {
      groups.set(key, {
        key,
        count: 1,
        lastDate: op.date,
        sign: op.sign,
        amount: op.amount,
        note,
        typeId: op.type_id,
        typeName: op.type?.name ?? '',
        userId: op.user_id,
        userName: op.user?.name ?? '',
      })
    }
  }
  return [...groups.values()]
    .filter((g) => (futureCount.get(g.key) ?? 0) < g.count)
    .sort((a, b) => b.count - a.count || b.lastDate.localeCompare(a.lastDate) || a.key.localeCompare(b.key))
    .slice(0, limit)
}

export function frequentOperationQuery(f: FrequentOperation) {
  return {
    path: '/operations/new',
    query: {
      type_id: f.typeId,
      sign: f.sign,
      user_id: f.userId,
      amount: f.amount,
      note: f.note,
    },
  }
}
