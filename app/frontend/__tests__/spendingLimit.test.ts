import { describe, it, expect } from 'vitest'
import {
  limitAmount,
  effectiveRoof,
  limitJsonToEntries,
  entriesToLimitJson,
  extractLimitExtras,
  validateLimitEntries,
} from '../utils/spendingLimit'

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

  it('picks the right entry on day-01 dates regardless of the local timezone', () => {
    const l = {
      '1': { year: 2026, month: 11, amount: 100 },
      '2': { year: 2026, month: 12, amount: 300 },
    }
    expect(limitAmount(l, '2026-12-01')).toEqual({ year: 2026, month: 12, amount: 300 })
    expect(limitAmount(l, '2026-11-01')).toEqual({ year: 2026, month: 11, amount: 100 })
  })

  it('ignores structurally invalid entries (bad month, NaN amount, odd keys)', () => {
    const dirty = {
      '1': { year: 2025, month: 6, amount: 100 },
      '2': { year: 2025, month: 13, amount: 999 },
      '3': { year: 2025, month: 7, amount: NaN },
      Infinity: { year: 2025, month: 1, amount: 777 },
      '0x10': { year: 2025, month: 1, amount: 888 },
    } as never
    expect(limitAmount(dirty, '2026-11-27')).toEqual({ year: 2025, month: 6, amount: 100 })
  })

  it('returns undefined for an unparseable date', () => {
    expect(limitAmount(limit, 'not-a-date')).toBeUndefined()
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

describe('limit JSON <-> entries', () => {
  it('limitJsonToEntries sorts entries by date and ignores non-numeric or invalid entries', () => {
    const limit = {
      '2': { year: 2026, month: 6, amount: 200 },
      '1': { year: 2019, month: 4, amount: 100 },
      '3': { year: 2026, month: 13, amount: 500 }, // invalid month, dropped
      note: { year: 2027, month: 1, amount: 999 } as never,
    }
    expect(limitJsonToEntries(limit)).toEqual([
      { year: 2019, month: 4, amount: 100 },
      { year: 2026, month: 6, amount: 200 },
    ])
    expect(limitJsonToEntries(null)).toEqual([])
    expect(limitJsonToEntries(undefined)).toEqual([])
  })

  it('entriesToLimitJson builds the keyed JSON and drops invalid entries', () => {
    expect(
      entriesToLimitJson([
        { year: 2026, month: 1, amount: 100 },
        { year: 2026, month: 6, amount: 0 }, // zero is valid: roof 0 from that month
      ]),
    ).toEqual({
      '1': { year: 2026, month: 1, amount: 100 },
      '2': { year: 2026, month: 6, amount: 0 },
    })
    expect(entriesToLimitJson([])).toBeUndefined()
  })

  it('extractLimitExtras keeps non-numeric keys and entriesToLimitJson preserves them on save', () => {
    const limit = {
      note: 'legacy metadata',
      '1': { year: 2026, month: 1, amount: 100 },
    } as never
    const extras = extractLimitExtras(limit)
    expect(extras).toEqual({ note: 'legacy metadata' })
    expect(entriesToLimitJson([{ year: 2026, month: 2, amount: 200 }], extras)).toEqual({
      note: 'legacy metadata',
      '1': { year: 2026, month: 2, amount: 200 },
    })
    expect(extractLimitExtras(null)).toEqual({})
  })

  it('round-trips through JSON', () => {
    const entries = [{ year: 2026, month: 1, amount: 100 }]
    expect(limitJsonToEntries(entriesToLimitJson(entries))).toEqual(entries)
  })

  it('validateLimitEntries flags duplicates and invalid values', () => {
    const errs = validateLimitEntries([
      { year: 2026, month: 1, amount: 100 },
      { year: 2026, month: 1, amount: 200 },
      { year: 2026, month: 13, amount: 50 },
      { year: 0, month: 3, amount: -5 },
      { year: 1, month: 3, amount: 10 },
      { year: 10000, month: 3, amount: 10 },
    ])
    expect(errs.some((e) => e.includes('duplicata'))).toBe(true)
    expect(errs.some((e) => e.includes('mese tra 1 e 12'))).toBe(true)
    expect(errs.some((e) => e.includes('anno valido'))).toBe(true)
    expect(errs.some((e) => e.includes('maggiore o uguale a zero'))).toBe(true)
    expect(validateLimitEntries([{ year: 2026, month: 1, amount: 100 }])).toEqual([])
    expect(validateLimitEntries([{ year: 2000, month: 12, amount: 1 }])).toEqual([])
  })
})

describe('zero-amount limit entries', () => {
  it('accepts amount 0 as a valid variation (roof zero from that month)', () => {
    expect(validateLimitEntries([{ year: 2026, month: 6, amount: 0 }])).toEqual([])
    const json = entriesToLimitJson([{ year: 2026, month: 6, amount: 0 }])
    expect(json).toEqual({ '1': { year: 2026, month: 6, amount: 0 } })
    expect(limitAmount(json!, '2026-06-15')?.amount).toBe(0)
    expect(limitAmount(json!, '2026-05-15')).toBeUndefined()
  })
})
