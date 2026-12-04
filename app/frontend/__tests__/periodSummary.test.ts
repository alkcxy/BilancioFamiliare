import { describe, it, expect } from 'vitest'
import {
  spendingTypeIds,
  avgMonthlyIncome12m,
  monthVsAvgIncome,
  yearVsIncome,
  yearIncomeRef,
  monthlyLimitAvgForYear,
  limitsVsIncome,
} from '../utils/periodSummary'
import { op } from './fixtures/operation'

const pad2 = (n: number) => String(n).padStart(2, '0')

function type(id: number, name: string, extra: Record<string, unknown> = {}) {
  return { id, name, ...extra } as never
}

interface MkOpts {
  sign?: '+' | '-'
  amount?: number
  typeId?: number
  t?: ReturnType<typeof type>
  year?: number
  month?: number
  day?: number
}

function mk(id: number, opts: MkOpts = {}) {
  const {
    sign = '-',
    amount = 100,
    typeId = 1,
    t = type(typeId, `Cat${typeId}`),
    year = 2026,
    month = 3,
    day = 10,
  } = opts
  return op({ id, sign, amount, type_id: typeId, type: t, year, month, day, date: `${year}-${pad2(month)}-${pad2(day)}` })
}

const STIPENDIO = type(9, 'Stipendio')

describe('spendingTypeIds', () => {
  it('marks a type with at least one debit as spending; pure-credit types are income', () => {
    const ops = [mk(1, { sign: '-', typeId: 1 }), mk(2, { sign: '+', typeId: 9, t: STIPENDIO })]
    expect([...spendingTypeIds(ops)].sort((a, b) => a - b)).toEqual([1])
  })
})

describe('avgMonthlyIncome12m', () => {
  it('averages income over the 12 months ending at (year, month), excluding older ops and credits on spending types', () => {
    const ops = [
      mk(1, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: 3 }),
      mk(2, { sign: '+', amount: 600, typeId: 9, t: STIPENDIO, year: 2025, month: 4 }), // window starts 2025-04
      mk(3, { sign: '+', amount: 9999, typeId: 9, t: STIPENDIO, year: 2025, month: 3 }), // outside window
      mk(4, { sign: '+', amount: 500, typeId: 1, year: 2026, month: 3 }), // credit on a spending type: refund, not income
      mk(5, { sign: '-', amount: 100, typeId: 1, year: 2026, month: 3 }),
    ]
    expect(avgMonthlyIncome12m(ops, 2026, 3)).toBe(150) // (1200 + 600) / 12
  })

  it('rounds to 2 decimals like the backend', () => {
    const ops = [mk(1, { sign: '+', amount: 1000, typeId: 9, t: STIPENDIO, year: 2026, month: 1 })]
    expect(avgMonthlyIncome12m(ops, 2026, 1)).toBeCloseTo(1000 / 12, 2)
  })
})

describe('monthVsAvgIncome', () => {
  const monthOps = [
    mk(1, { sign: '-', amount: 300, typeId: 1, t: type(1, 'Casa'), year: 2026, month: 11 }),
    mk(2, { sign: '-', amount: 200, typeId: 2, t: type(2, 'Auto'), year: 2026, month: 11 }),
    mk(3, { sign: '+', amount: 50, typeId: 1, t: type(1, 'Casa'), year: 2026, month: 11 }), // refund lowers net spending
    mk(4, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: 11 }),
  ]
  // 12 income ops of 1200 inside the window 2025-12 .. 2026-11
  const windowOps = Array.from({ length: 12 }, (_, i) =>
    mk(100 + i, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: i === 0 ? 2025 : 2026, month: i === 0 ? 12 : i }))

  it('computes net spending of the month vs the trailing 12-month average income', () => {
    const res = monthVsAvgIncome(monthOps, windowOps, 2026, 11, new Date(2026, 11, 15))
    expect(res.totalSpending).toBeCloseTo(450) // 300 + 200 - 50 refund
    expect(res.incomeRef).toBeCloseTo(1200)
    expect(res.over).toBe(false)
    expect(res.byType).toEqual([
      { type_id: 1, name: 'Casa', amount: 250 },
      { type_id: 2, name: 'Auto', amount: 200 },
    ])
  })

  it('flags over when net spending exceeds the average income', () => {
    const res = monthVsAvgIncome([mk(1, { sign: "-", amount: 1300, typeId: 1, year: 2026, month: 11 })], windowOps, 2026, 11, new Date(2026, 11, 15))
    expect(res.totalSpending).toBeCloseTo(1300)
    expect(res.incomeRef).toBeCloseTo(1200)
    expect(res.over).toBe(true)
  })
})

describe('yearVsIncome', () => {
  it('compares yearly net spending against yearly income', () => {
    const yOps = [
      mk(1, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: 1 }),
      mk(2, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: 2 }),
      mk(3, { sign: '-', amount: 1000, typeId: 1, t: type(1, 'Casa'), year: 2026, month: 5 }),
      mk(4, { sign: '+', amount: 100, typeId: 1, t: type(1, 'Casa'), year: 2026, month: 6 }),
    ]
    const res = yearVsIncome(yOps)
    expect(res.incomeRef).toBeCloseTo(2400)
    expect(res.totalSpending).toBeCloseTo(900)
    expect(res.over).toBe(false)
    expect(res.byType).toEqual([{ type_id: 1, name: 'Casa', amount: 900 }])
  })

  it('flags over when spending exceeds income', () => {
    const yOps = [
      mk(1, { sign: '+', amount: 1000, typeId: 9, t: STIPENDIO, year: 2026, month: 1 }),
      mk(2, { sign: '-', amount: 1500, typeId: 1, year: 2026, month: 2 }),
    ]
    expect(yearVsIncome(yOps).over).toBe(true)
  })
})

describe('monthlyLimitAvgForYear', () => {
  it('averages the effective monthly limit over the 12 months of the year (mid-year change)', () => {
    const t = type(1, 'Sport', {
      spending_limit: {
        '1': { year: 2026, month: 1, amount: 100 },
        '2': { year: 2026, month: 7, amount: 200 },
      },
    })
    expect(monthlyLimitAvgForYear(t, 2026)).toBe(150) // (6*100 + 6*200) / 12
  })

  it('falls back to spending_roof when no limit entry applies', () => {
    expect(monthlyLimitAvgForYear(type(1, 'Casa', { spending_roof: 100 }), 2026)).toBe(100)
  })

  it('applies a limit entry from a previous year to all 12 months', () => {
    const t = type(1, 'Casa', { spending_limit: { '1': { year: 2025, month: 6, amount: 80 } } })
    expect(monthlyLimitAvgForYear(t, 2026)).toBe(80)
  })

  it('returns 0 when the type has neither limit nor roof', () => {
    expect(monthlyLimitAvgForYear(type(1, 'Altro'), 2026)).toBe(0)
  })
})

describe('yearIncomeRef', () => {
  const today = new Date(2026, 11, 4) // 2026-12-04
  const y2025 = [
    mk(1, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2025, month: 6 }),
    mk(2, { sign: '+', amount: 600, typeId: 9, t: STIPENDIO, year: 2025, month: 8 }),
  ]
  const y2026 = [mk(3, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: 3 })]
  const window = [...y2025, ...y2026]

  it('uses the 12 months of the year for a consolidated past year', () => {
    expect(yearIncomeRef(y2025, window, 2025, today)).toBeCloseTo((1200 + 600) / 12)
  })

  it('uses the trailing 12 months for the current year', () => {
    // window gen..dic 2026 contains only the March salary -> 1200/12
    expect(yearIncomeRef(y2026, window, 2026, today)).toBeCloseTo(100)
  })

  it('uses the trailing 12 months for a future year instead of 0', () => {
    expect(yearIncomeRef([], window, 2027, today)).toBeCloseTo(100)
  })

  it('uses the trailing 12 COMPLETE months (ending last month) when the current month has no income yet', () => {
    // salary every month dic 2025 .. nov 2026 (12 full months); dic 2026 is still empty (today is 2026-12-04)
    const ops = [
      ...Array.from({ length: 12 }, (_, i) => {
        const y = i === 0 ? 2025 : 2026
        const m = i === 0 ? 12 : i
        return mk(200 + i, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: y, month: m })
      }),
    ]
    // window gen..dic 2026 (current month included) would give 11*1200/12 = 1100
    expect(yearIncomeRef([], ops, 2026, today)).toBeCloseTo(1200)
  })

  it('includes the current month in the window when it already has income (salary booked)', () => {
    // salary every month gen..dic 2026, december already booked; today is 2026-12-04
    const ops = Array.from({ length: 12 }, (_, i) =>
      mk(300 + i, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: i + 1 }))
    // window gen..dic 2026 = 12*1200/12 = 1200; ending last month would give nov 2025..ott 2026 = 10*1200/12 = 1000
    expect(yearIncomeRef([], ops, 2026, today)).toBeCloseTo(1200)
  })
})

describe('monthVsAvgIncome consolidated vs rolling', () => {
  const today = new Date(2026, 11, 4)
  const y2025 = [
    mk(1, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2025, month: 6 }),
    mk(2, { sign: '+', amount: 600, typeId: 9, t: STIPENDIO, year: 2025, month: 8 }),
  ]
  const y2026 = [mk(3, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2026, month: 3 })]
  const window = [...y2025, ...y2026]

  it('for a month in a consolidated past year, averages income over all months of that year', () => {
    const res = monthVsAvgIncome([mk(9, { sign: '-', amount: 100, typeId: 1, year: 2025, month: 3 })], window, 2025, 3, today)
    expect(res.incomeRef).toBeCloseTo((1200 + 600) / 12)
  })

  it('for a month in the current year, uses the trailing 12 months', () => {
    const res = monthVsAvgIncome([mk(9, { sign: '-', amount: 100, typeId: 1, year: 2026, month: 3 })], window, 2026, 3, today)
    expect(res.incomeRef).toBeCloseTo(100)
  })
})

describe('limitsVsIncome', () => {
  it('for a future year with no operations, active types still count toward the limits', () => {
    const today = new Date(2026, 11, 4)
    const types = [
      type(1, 'Casa', { spending_roof: 100, spending_limit: { '1': { year: 2027, month: 6, amount: 200 } } }),
      type(2, 'Sport', { spending_roof: 50 }),
    ]
    const res = limitsVsIncome([], 2027, [], today, types)
    // Casa: gen..mag roof 100, giu..dic limite 200 -> (5*100 + 7*200)/12 = 158.33; Sport: 50
    expect(res.byType).toEqual([
      { type_id: 1, name: 'Casa', amount: 158.33 },
      { type_id: 2, name: 'Sport', amount: 50 },
    ])
    expect(res.totalLimit).toBeCloseTo(208.33)
  })

  it('a future limit applies from its month onward when the type has real spending in the period', () => {
    const today = new Date(2026, 11, 4)
    const t = type(1, 'Casa', { spending_roof: 100, spending_limit: { '1': { year: 2027, month: 6, amount: 200 } } })
    const yOps = [mk(1, { sign: '-', amount: 50, typeId: 1, t, year: 2027, month: 2 })]
    const res = limitsVsIncome(yOps, 2027, yOps, today, [t])
    // gen..mag roof 100, giu..dic limite 200 -> (5*100 + 7*200)/12 = 158.33
    expect(res.byType).toEqual([{ type_id: 1, name: 'Casa', amount: 158.33 }])
    expect(res.totalLimit).toBeCloseTo(158.33)
  })

  it('excludes only disabled types from the limits; active types count even without spending in the period', () => {
    const today = new Date(2026, 11, 4)
    const tOff = type(1, 'Casa', { disabled: true, spending_roof: 100 })
    const tOn = type(2, 'Auto', { spending_roof: 500 })
    const tNoSpend = type(3, 'Sport', { spending_roof: 300 })
    const yOps = [
      mk(1, { sign: '-', amount: 50, typeId: 1, t: tOff, year: 2026, month: 3 }), // disabled but spent
      mk(2, { sign: '-', amount: 200, typeId: 2, t: tOn, year: 2026, month: 3 }),
      mk(3, { sign: '+', amount: 2400, typeId: 9, t: STIPENDIO, year: 2026, month: 1 }),
    ]
    const res = limitsVsIncome(yOps, 2026, yOps, today, [tOff, tOn, tNoSpend])
    expect(res.byType).toEqual([
      { type_id: 2, name: 'Auto', amount: 500 },
      { type_id: 3, name: 'Sport', amount: 300 },
    ])
    expect(res.totalLimit).toBeCloseTo(800)
  })

  it('sums the yearly average limits of the types present in the year vs the average monthly income of the year', () => {
    const yOps = [
      mk(1, { sign: '+', amount: 2400, typeId: 9, t: STIPENDIO, year: 2026, month: 1 }),
      mk(2, { sign: '-', amount: 500, typeId: 1, t: type(1, 'Casa', { spending_limit: { '1': { year: 2026, month: 1, amount: 100 } } }), year: 2026, month: 2 }),
      mk(3, { sign: '-', amount: 800, typeId: 2, t: type(2, 'Sport', { spending_roof: 200 }), year: 2026, month: 3 }),
      mk(4, { sign: '-', amount: 50, typeId: 3, t: type(3, 'Extra'), year: 2026, month: 4 }), // no roof: excluded from limits
    ]
    const res = limitsVsIncome(yOps, 2026)
    expect(res.incomeRef).toBeCloseTo(200) // 2400 / 12
    expect(res.totalLimit).toBeCloseTo(300)
    expect(res.over).toBe(true)
    expect(res.byType).toEqual([
      { type_id: 2, name: 'Sport', amount: 200 },
      { type_id: 1, name: 'Casa', amount: 100 },
    ])
  })
})
