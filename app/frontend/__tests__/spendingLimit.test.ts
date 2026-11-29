import { describe, it, expect } from 'vitest'
import { limitAmount, effectiveRoof } from '../utils/spendingLimit'

describe('limitAmount', () => {
  const limit = {
    '1': { year: 2025, month: 6, amount: 100 },
    '2': { year: 2026, month: 1, amount: 200 },
    '3': { year: 2026, month: 3, amount: 300 },
  }

  it('picks the latest entry not after the reference date', () => {
    expect(limitAmount(limit, '2026-02-15')).toEqual({ year: 2026, month: 1, amount: 200 })
    expect(limitAmount(limit, '2026-03-01')).toEqual({ year: 2026, month: 3, amount: 300 })
  })

  it('falls back to an older year when no entry in the current year', () => {
    expect(limitAmount(limit, '2025-12-31')).toEqual({ year: 2025, month: 6, amount: 100 })
  })

  it('ignores non-numeric keys and future entries', () => {
    const withJunk = { ...limit, note: { year: 2027, month: 1, amount: 999 } as never }
    expect(limitAmount(withJunk, '2026-11-20')).toEqual({ year: 2026, month: 3, amount: 300 })
  })
})

describe('effectiveRoof', () => {
  it('uses the spending_limit entry when present for the month', () => {
    const type = {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 11, amount: 250 } },
    }
    expect(effectiveRoof(type, '2026-11-27')).toBe(250)
  })

  it('falls back to spending_roof when no limit entry applies yet (future entry)', () => {
    const type = {
      spending_roof: 500,
      spending_limit: { '1': { year: 2026, month: 12, amount: 250 } },
    }
    expect(effectiveRoof(type, '2026-11-27')).toBe(500)
  })

  it('returns spending_roof when there is no spending_limit', () => {
    expect(effectiveRoof({ spending_roof: 500 }, '2026-11-27')).toBe(500)
  })

  it('returns null when neither roof nor limit is set', () => {
    expect(effectiveRoof({}, '2026-11-27')).toBeNull()
  })
})
