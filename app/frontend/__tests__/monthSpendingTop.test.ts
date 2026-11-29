import { describe, it, expect } from 'vitest'
import { monthSpendingTop, yearOpsForType, yearSpendingTop, yearAllCategories } from '../utils/monthSpendingTop'
import { op } from './fixtures/operation'

const REF = '2026-11-27'

function type(id: number, name: string, extra: Record<string, unknown> = {}) {
  return { id, name, ...extra }
}

function monthOp(id: number, amount: number, t: ReturnType<typeof type>, month = 11) {
  return op({ id, amount, type: t, type_id: t.id, year: 2026, month, day: 1, date: `2026-${String(month).padStart(2, '0')}-01` })
}

describe('monthSpendingTop', () => {
  it('groups current-month expenses by category and ignores income', () => {
    const mOps = [
      monthOp(1, 30, type(1, 'Alimentari')),
      monthOp(2, 20, type(1, 'Alimentari')),
      monthOp(3, 999, type(1, 'Alimentari'), 11),
    ]
    const res = monthSpendingTop([mOps[0], mOps[1], { ...mOps[2], sign: '+' }], [], REF)
    expect(res.topAbsolute).toHaveLength(1)
    expect(res.topAbsolute[0]).toMatchObject({ typeName: 'Alimentari', total: 50 })
  })

  it('limits the absolute list to 5 entries ordered by current-month total', () => {
    const mOps = Array.from({ length: 8 }, (_, i) => monthOp(i + 1, (i + 1) * 100, type(i + 1, `Cat${i + 1}`)))
    const res = monthSpendingTop(mOps, [], REF, 5)
    expect(res.topAbsolute.map((e) => e.typeName)).toEqual(['Cat8', 'Cat7', 'Cat6', 'Cat5', 'Cat4'])
  })

  it('computes overage on the yearly average (year total / 12) vs the roof', () => {
    const roof = type(1, 'Sport', { spending_roof: 100 })
    // November: 150; rest of year: 11 x 90 = 990 -> year total 1140 -> avg 95 -> under roof
    const mOps = [monthOp(1, 150, roof)]
    const yOps = [monthOp(1, 150, roof), ...Array.from({ length: 11 }, (_, i) => monthOp(10 + i, 90, roof, (i % 11) + 1))]
    const res = monthSpendingTop(mOps, yOps, REF)
    expect(res.topOverAmount).toHaveLength(0)

    // now year total 2400 -> avg 200 -> over by 100 EUR, 100%
    const yOps2 = Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 200, roof, (i % 12) + 1))
    const res2 = monthSpendingTop(mOps, yOps2, REF)
    const sport = res2.topOverAmount[0]
    expect(sport.yearAvg).toBeCloseTo(200)
    expect(sport.overAmount).toBeCloseTo(100)
    expect(sport.overPct).toBeCloseTo(100)
    expect(res2.topAbsolute[0].total).toBe(150) // absolute stays current-month
  })

  it('sorts overage lists desc and includes categories with no current-month spend', () => {
    const a = type(1, 'Auto', { spending_roof: 100 })
    const b = type(2, 'Casa', { spending_roof: 100 })
    // Auto: year 1200 -> avg 100, not over; make it 1560 -> avg 130 -> +30
    // Casa: year 2400 -> avg 200 -> +100, no November ops
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 130, a, (i % 12) + 1)),
      ...Array.from({ length: 12 }, (_, i) => monthOp(100 + i, 200, b, (i % 12) + 1)),
    ]
    const mOps = [monthOp(200, 130, a, 11)]
    const res = monthSpendingTop(mOps, yOps, REF)
    expect(res.topOverAmount.map((e) => e.typeName)).toEqual(['Casa', 'Auto'])
    expect(res.topOverPct.map((e) => e.typeName)).toEqual(['Casa', 'Auto'])
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(100)
    expect(res.topOverAmount[1].overAmount).toBeCloseTo(30)
  })

  it('prefers the spending_limit entry over spending_roof for the current month', () => {
    const t = type(1, 'Sport', {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 11, amount: 100 } },
    })
    const yOps = Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 150, t, (i % 12) + 1)) // avg 150
    const res = monthSpendingTop([monthOp(99, 150, t, 11)], yOps, REF)
    expect(res.topOverAmount[0].roof).toBe(100)
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(50)
  })

  it('yearSpendingTop returns three top-5 lists on yearly totals (over vs roof*12)', () => {
    const t = type(1, 'Sport', { spending_roof: 100 }) // yearly roof 1200
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 150, t, (i % 12) + 1)), // 1800 -> +600, +50%
      ...Array.from({ length: 12 }, (_, i) => monthOp(50 + i, 80, type(2, 'Casa', { spending_roof: 100 }), (i % 12) + 1)), // 960 < 1200
    ]
    const res = yearSpendingTop(yOps, REF)
    expect(res.topAbsolute[0]).toMatchObject({ typeName: 'Sport', total: 1800 })
    expect(res.topOverAmount).toHaveLength(1)
    expect(res.topOverAmount[0]).toMatchObject({ typeName: 'Sport', roof: 100 })
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(600)
    expect(res.topOverPct[0].overPct).toBeCloseTo(50)
  })

  it('yearSpendingTop prefers the spending_limit entry for the yearly roof', () => {
    const t = type(1, 'Sport', {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 1, amount: 100 } }, // yearly 1200
    })
    const yOps = Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 150, t, (i % 12) + 1)) // 1800
    const res = yearSpendingTop(yOps, REF)
    expect(res.topOverAmount[0].roof).toBe(100)
    expect(res.topOverAmount[0].overAmount).toBeCloseTo(600)
  })

  it('yearAllCategories returns every category sorted by year total desc, roofless included', () => {
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 100, type(1, 'Sport', { spending_roof: 50 }), (i % 12) + 1)),
      ...Array.from({ length: 12 }, (_, i) => monthOp(50 + i, 10, type(2, 'Extra'), (i % 12) + 1)),
    ]
    const res = yearAllCategories(yOps, REF)
    expect(res.map((e) => e.typeName)).toEqual(['Sport', 'Extra'])
    expect(res[0].roof).toBe(50)
    expect(res[1].roof).toBeNull()
  })

  it('yearOpsForType returns the category ops of the year, newest first', () => {
    const t = type(7, 'Sport')
    const ops = [
      monthOp(1, 10, t, 3),
      monthOp(2, 20, t, 11),
      monthOp(3, 30, t, 11),
      monthOp(4, 40, type(8, 'Altro'), 11),
    ]
    const res = yearOpsForType(ops, 7)
    expect(res.map((o) => o.id)).toEqual([3, 2, 1])
  })

  it('excludes under-roof and roofless categories from overage lists', () => {
    const withRoof = type(1, 'Casa', { spending_roof: 1000 })
    const noRoof = type(2, 'Extra')
    const yOps = [
      ...Array.from({ length: 12 }, (_, i) => monthOp(i + 1, 50, withRoof, (i % 12) + 1)), // avg 50 < 1000
      ...Array.from({ length: 12 }, (_, i) => monthOp(50 + i, 10, noRoof, (i % 12) + 1)),
    ]
    const res = monthSpendingTop(yOps, yOps, REF)
    expect(res.topOverAmount).toHaveLength(0)
    expect(res.topOverPct).toHaveLength(0)
    expect(res.topAbsolute.find((e) => e.typeName === 'Extra')!.roof).toBeNull()
  })
})
