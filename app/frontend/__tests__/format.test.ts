import { describe, it, expect } from 'vitest'
import { currency } from '../utils/format'

describe('currency', () => {
  it('formats numbers with the Italian decimal comma, never a dot', () => {
    expect(currency(1000)).toMatch(/^\d[\d.]*,\d{2}\s€$/)
    expect(currency(1234.5)).not.toMatch(/\.\d{2}\s€$/)
    expect(currency(1234.5)).toMatch(/,\d{2}\s€$/)
  })

  it('coerces numeric strings (BigDecimal serialized as string) instead of showing the raw dot', () => {
    expect(currency('1000.0')).toBe(currency(1000))
    expect(currency('12.5')).toBe(currency(12.5))
    expect(currency('12.5')).toMatch(/^12,50\s€$/)
  })

  it('handles null and empty', () => {
    expect(currency(null)).toBe('')
    expect(currency(undefined)).toBe('')
    expect(currency('')).toBe('')
  })
})
