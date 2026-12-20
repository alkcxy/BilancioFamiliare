import { describe, it, expect } from 'vitest'
import { currency, parseItAmount, formatItAmount, axisEuro, kindLabel } from '../utils/format'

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

describe('parseItAmount', () => {
  it('treats the comma as decimal separator', () => {
    expect(parseItAmount('10,50')).toBe(10.5)
    expect(parseItAmount('0,99')).toBe(0.99)
  })

  it('treats the dot as thousands separator when a comma is present', () => {
    expect(parseItAmount('1.500,50')).toBe(1500.5)
    expect(parseItAmount('1.234.567,89')).toBe(1234567.89)
  })

  it('treats a dot followed by exactly 3 digits as thousands separator', () => {
    expect(parseItAmount('1.500')).toBe(1500)
  })

  it('keeps a dot as decimal separator otherwise', () => {
    expect(parseItAmount('10.5')).toBe(10.5)
  })

  it('strips euro sign and spaces, handles empty and invalid', () => {
    expect(parseItAmount(' 1.500,50 € ')).toBe(1500.5)
    expect(parseItAmount('')).toBeNull()
    expect(parseItAmount('abc')).toBeNull()
  })

  it('handles negative amounts and dot with 2 digits stays decimal', () => {
    expect(parseItAmount('-1.500,50')).toBe(-1500.5)
    expect(parseItAmount('-10,5')).toBe(-10.5)
    expect(parseItAmount('1.50')).toBe(1.5)
  })
})

describe('formatItAmount', () => {
  it('formats with the Italian decimal comma, never a dot', () => {
    expect(formatItAmount(1500.5)).toMatch(/500,50$/)
    expect(formatItAmount(1500.5)).not.toMatch(/\.\d{2}$/)
    expect(formatItAmount(0)).toBe('0,00')
  })

  it('handles null', () => {
    expect(formatItAmount(null)).toBe('')
    expect(formatItAmount(undefined)).toBe('')
  })
})

describe('axisEuro', () => {
  it('labels values in plain euros, never k€/M€', () => {
    expect(axisEuro(0)).toBe('0 €')
    expect(axisEuro(500)).toBe('500 €')
    expect(axisEuro(1500)).toMatch(/^1[.]?500 €$/)
    expect(axisEuro(2_500_000)).toMatch(/^2[.]?500[.]?000 €$/)
    expect(axisEuro(1500)).not.toMatch(/k€|M€/)
  })

  it('rounds to whole euros and keeps the sign', () => {
    expect(axisEuro(12.5)).toBe('13 €')
    expect(axisEuro(-1500)).toMatch(/^-1[.]?500 €$/)
  })
})

describe('kindLabel', () => {
  it('maps each account kind to its Italian label', () => {
    expect(kindLabel('cash')).toBe('💵 Contanti')
    expect(kindLabel('investment')).toBe('📈 Investimento')
    expect(kindLabel('bank')).toBe('🏦 Banca')
  })
})
