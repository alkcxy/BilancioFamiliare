import { describe, it, expect } from 'vitest'
import { monthSpendingTop } from '../utils/monthSpendingTop'
import { op } from './fixtures/operation'

const REF = '2026-11-27'

function type(id: number, name: string, extra: Record<string, unknown> = {}) {
  return { id, name, ...extra }
}

describe('monthSpendingTop', () => {
  it('groups expenses by category name and ignores income', () => {
    const ops = [
      op({ id: 1, amount: 30, type: type(1, 'Alimentari') }),
      op({ id: 2, amount: 20, type: type(1, 'Alimentari') }),
      op({ id: 3, amount: 999, sign: '+', type: type(1, 'Alimentari') }),
      op({ id: 4, amount: 10, type: type(2, 'Sport') }),
    ]
    const res = monthSpendingTop(ops, REF)
    expect(res.topAbsolute).toHaveLength(2)
    expect(res.topAbsolute[0]).toMatchObject({ typeName: 'Alimentari', total: 50 })
    expect(res.topAbsolute[1]).toMatchObject({ typeName: 'Sport', total: 10 })
  })

  it('limits each list to 5 entries ordered by the right metric', () => {
    const ops = Array.from({ length: 8 }, (_, i) =>
      op({ id: i + 1, amount: (i + 1) * 100, type: type(i + 1, `Cat${i + 1}`) }),
    )
    const res = monthSpendingTop(ops, REF, 5)
    expect(res.topAbsolute.map((e) => e.typeName)).toEqual(['Cat8', 'Cat7', 'Cat6', 'Cat5', 'Cat4'])
  })

  it('computes overage vs spending_roof and sorts over lists desc', () => {
    const ops = [
      op({ id: 1, amount: 150, type: type(1, 'Sport', { spending_roof: 100 }) }), // +50 EUR, +50%
      op({ id: 2, amount: 400, type: type(2, 'Auto', { spending_roof: 300 }) }), // +100 EUR, +33%
      op({ id: 3, amount: 90, type: type(3, 'Casa', { spending_roof: 100 }) }), // under roof
      op({ id: 4, amount: 10, type: type(4, 'Extra') }), // no roof
    ]
    const res = monthSpendingTop(ops, REF)
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Auto', 'Sport'])
    expect(res.topOverPct.map((e) => e.typeName)).toEqual(['Sport', 'Auto'])
    const sport = res.topOverAmount.find((e) => e.typeName === 'Sport')!
    expect(sport.roof).toBe(100)
    expect(sport.overAmount).toBeCloseTo(50)
    expect(sport.overPct).toBeCloseTo(50)
  })

  it('prefers the spending_limit entry over spending_roof for the current month', () => {
    const ops = [
      op({
        id: 1,
        amount: 120,
        type: type(1, 'Sport', {
          spending_roof: 500,
          spending_limit: { '1': { year: 2026, month: 11, amount: 100 } },
        }),
      }),
    ]
    const res = monthSpendingTop(ops, REF)
    const sport = res.topOverAmount[0]
    expect(sport.roof).toBe(100)
    expect(sport.overAmount).toBeCloseTo(20)
  })

  it('excludes under-roof and roofless categories from the overage lists', () => {
    const ops = [
      op({ id: 1, amount: 80, type: type(1, 'Casa', { spending_roof: 100 }) }),
      op({ id: 2, amount: 10, type: type(2, 'Extra') }),
    ]
    const res = monthSpendingTop(ops, REF)
    expect(res.topOverAmount).toHaveLength(0)
    expect(res.topOverPct).toHaveLength(0)
    expect(res.topAbsolute).toHaveLength(2)
    expect(res.topAbsolute.find((e) => e.typeName === 'Extra')!.roof).toBeNull()
  })
})
