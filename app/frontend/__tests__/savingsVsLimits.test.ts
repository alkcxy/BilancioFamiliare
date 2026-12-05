import { describe, it, expect } from 'vitest'
import { savingsVsLimits, monthlyLimit, yearlyLimit } from '../utils/savingsVsLimits'
import { op } from './fixtures/operation'
import type { OperationType } from '../types'

const pad2 = (n: number) => String(n).padStart(2, '0')
const round2 = (n: number) => Math.round(n * 100) / 100

function type(id: number, name: string, extra: Partial<OperationType> & { master_type_id?: number | null } = {}): OperationType {
  return { id, name, ...extra }
}

function mk(
  id: number,
  opts: { sign?: '+' | '-'; amount?: number; typeId?: number; t?: OperationType; year?: number; month?: number; day?: number },
) {
  const { sign = '-', amount = 100, typeId = 1, t = type(typeId, `Cat${typeId}`), year = 2026, month = 3, day = 10 } = opts
  return op({
    id,
    sign,
    amount,
    type_id: typeId,
    type: t,
    year,
    month,
    day,
    date: `${year}-${pad2(month)}-${pad2(day)}`,
  })
}

describe('monthlyLimit', () => {
  it('falls back to spending_roof when no entry applies', () => {
    expect(monthlyLimit(type(1, 'Casa', { spending_roof: 100 }), 2026, 3)).toBe(100)
  })

  it('uses the latest entry valid from its (year, month) onward', () => {
    const t = type(1, 'Sport', {
      spending_roof: 100,
      spending_limit: { '1': { year: 2026, month: 4, amount: 10 } },
    })
    expect(monthlyLimit(t, 2026, 3)).toBe(100)
    expect(monthlyLimit(t, 2026, 4)).toBe(10)
    expect(monthlyLimit(t, 2027, 1)).toBe(10)
  })

  it('returns null when neither entries nor roof exist', () => {
    expect(monthlyLimit(type(1, 'Vuoto'), 2026, 3)).toBeNull()
  })
})

describe('yearlyLimit', () => {
  it('sums the 12 monthly roofs', () => {
    expect(yearlyLimit(type(1, 'Casa', { spending_roof: 100 }), 2026)).toBe(1200)
  })

  it('honors mid-year limit changes', () => {
    const t = type(1, 'Sport', {
      spending_roof: 100,
      spending_limit: { '1': { year: 2026, month: 6, amount: 200 } },
    })
    // jan-may 100, jun-dec 200
    expect(yearlyLimit(t, 2026)).toBe(5 * 100 + 7 * 200)
    // before the change year only the roof applies
    expect(yearlyLimit(t, 2025)).toBe(1200)
  })

  it('returns null without roof and entries', () => {
    expect(yearlyLimit(type(1, 'Vuoto'), 2026)).toBeNull()
  })
})

describe('savingsVsLimits (year)', () => {
  it('computes saved per category, excluding overspent ones from the rows but not from the totals', () => {
    const casa = type(1, 'Casa', { spending_roof: 100 }) // yearly limit 1200
    const auto = type(2, 'Auto', { spending_roof: 500 }) // yearly limit 6000
    const sport = type(3, 'Sport', { spending_roof: 1000, disabled: true })
    const stipendio = type(9, 'Stipendio', { income: true })
    const ops = [
      mk(1, { amount: 300, typeId: 1, t: casa }),
      mk(2, { amount: 7000, typeId: 2, t: auto }),
      mk(3, { amount: 10, typeId: 3, t: sport }),
      mk(4, { sign: '+', amount: 2000, typeId: 9, t: stipendio }),
    ]
    const s = savingsVsLimits(ops, [casa, auto, sport, stipendio], 2026)
    expect(s.rows).toEqual([{ type_id: 1, name: 'Casa', limit: 1200, spent: 300, saved: 900, pct: 75 }])
    expect(s.altro).toBeNull()
    // totals cover every enabled category with a limit, even the overspent one
    expect(s.totalLimit).toBe(7200)
    expect(s.totalSpent).toBe(7300)
    expect(s.variance).toBe(-100)
    expect(s.over).toBe(true)
  })

  it('counts a category with a limit but no operations as fully saved (future year)', () => {
    const casa = type(1, 'Casa', { spending_roof: 100 })
    const auto = type(2, 'Auto', { spending_roof: 500 })
    const s = savingsVsLimits([], [casa, auto], 2027)
    expect(s.rows.map((r) => [r.name, r.saved, r.pct])).toEqual([
      ['Auto', 6000, 100],
      ['Casa', 1200, 100],
    ])
    expect(s.variance).toBe(7200)
    expect(s.over).toBe(false)
  })

  it('splits top 5 and Altro, ties by name, credits reduce the spending', () => {
    const types: OperationType[] = []
    const ops = []
    for (let i = 1; i <= 7; i++) {
      const t = type(i, `Cat${i}`, { spending_roof: 100 }) // yearly 1200
      types.push(t)
      // Cat1..Cat7 spend 1200 - i*100 -> saved i*100 (100..700)
      ops.push(mk(i, { amount: 1200 - i * 100, typeId: i, t }))
    }
    // a credit on Cat1 lowers its spending by 50 -> saved 150
    ops.push(mk(100, { sign: '+', amount: 50, typeId: 1, t: types[0] }))
    const s = savingsVsLimits(ops, types, 2026)
    expect(s.rows.map((r) => r.name)).toEqual(['Cat7', 'Cat6', 'Cat5', 'Cat4', 'Cat3'])
    expect(s.rows[0]).toMatchObject({ saved: 700, pct: round2((700 / 1200) * 100) })
    expect(s.altro).not.toBeNull()
    expect(s.altro!.name).toBe('Altro')
    expect(s.altro!.saved).toBe(150 + 200) // Cat1 (100 + 50 credit) + Cat2
    expect(s.altro!.limit).toBe(2400)
    expect(s.altro!.pct).toBe(round2((350 / 2400) * 100))
  })

  it('sorts ties by name ascending', () => {
    const b = type(1, 'Beta', { spending_roof: 100 })
    const a = type(2, 'Alfa', { spending_roof: 100 })
    const s = savingsVsLimits([], [b, a], 2026)
    expect(s.rows.map((r) => r.name)).toEqual(['Alfa', 'Beta'])
  })

  it('excludes rows with saved exactly 0 from the rows but keeps them in the totals', () => {
    const casa = type(1, 'Casa', { spending_roof: 100 }) // 1200
    const ops = [mk(1, { amount: 1200, typeId: 1, t: casa })]
    const s = savingsVsLimits(ops, [casa], 2026)
    expect(s.rows).toEqual([])
    expect(s.altro).toBeNull()
    expect(s.variance).toBe(0)
    expect(s.over).toBe(false)
  })

  it('groups spending of synonym (leaf) types under their master category', () => {
    // operations are booked on leaf types; the limit lives on the master
    const casa = type(1, 'Casa', { spending_roof: 100, master_type_id: 1 }) // yearly limit 1200
    const spesero = type(5, 'Spesero', { master_type_id: 1 }) // leaf, no limit of its own
    const ops = [mk(1, { amount: 700, typeId: 5, t: spesero })]
    const s = savingsVsLimits(ops, [casa, spesero], 2026)
    expect(s.rows).toEqual([{ type_id: 1, name: 'Casa', limit: 1200, spent: 700, saved: 500, pct: round2((500 / 1200) * 100) }])
    expect(s.totalSpent).toBe(700)
    expect(s.variance).toBe(500)
    expect(s.over).toBe(false)
  })

  it('ignores operations of types not in the list and rounds to 2 decimals', () => {
    const casa = type(1, 'Casa', { spending_roof: 33.33 })
    const ops = [mk(1, { amount: 100.006, typeId: 1, t: casa }), mk(2, { amount: 999, typeId: 77 })]
    const s = savingsVsLimits(ops, [casa], 2026)
    expect(s.totalLimit).toBe(399.96)
    expect(s.rows[0].spent).toBe(100.01)
    expect(s.rows[0].saved).toBe(299.95)
  })
})

describe('savingsVsLimits (month)', () => {
  it('uses the single effective monthly limit for the viewed month', () => {
    const sport = type(1, 'Sport', {
      spending_roof: 100,
      spending_limit: { '1': { year: 2026, month: 4, amount: 10 } },
    })
    const march = savingsVsLimits([mk(1, { amount: 80, typeId: 1, t: sport, month: 3 })], [sport], 2026, 3)
    expect(march.rows[0]).toMatchObject({ limit: 100, spent: 80, saved: 20, pct: 20 })
    const april = savingsVsLimits([mk(1, { amount: 80, typeId: 1, t: sport, month: 4 })], [sport], 2026, 4)
    expect(april.rows).toEqual([]) // overspent: not listed
    expect(april.totalLimit).toBe(10)
    expect(april.totalSpent).toBe(80)
    expect(april.variance).toBe(-70)
    expect(april.over).toBe(true)
  })
})
