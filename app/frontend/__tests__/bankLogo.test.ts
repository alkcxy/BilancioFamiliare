import { describe, it, expect } from 'vitest'
import { bankLogoPath, accountIcon, accountBadge } from '../utils/bankLogo'

describe('bankLogoPath', () => {
  it.each([
    ['Conto Intesa Sanpaolo', '/logos/intesa-sanpaolo.svg'],
    ['INTESA', '/logos/intesa-sanpaolo.svg'],
    ['Sanpaolo County', '/logos/intesa-sanpaolo.svg'],
    ['UniCredit Banca', '/logos/unicredit.svg'],
    ['unicredit', '/logos/unicredit.svg'],
    ['BPER Banca', '/logos/bper.svg'],
    ['Banco BPM', '/logos/banco-bpm.svg'],
    ['Conto BPM', '/logos/banco-bpm.svg'],
    ['PayPal', '/logos/paypal.svg'],
    ['Carta Revolut', '/logos/revolut.svg'],
    ['N26', '/logos/n26.svg'],
    ['FinecoBank', '/logos/fineco.svg'],
    ['Widiba', '/logos/widiba.png'],
    ['Poste Italiane', '/logos/poste-italiane.svg'],
    ['BancoPosta', '/logos/poste-italiane.svg'],
    ['Amazon Pay', '/logos/amazon.svg'],
    ['Satispay', '/logos/satispay.svg'],
    ['Trade Republic', '/logos/trade-republic.svg'],
    ['isybank', '/logos/isybank.svg'],
    ['Monte dei Paschi di Siena', '/logos/monte-dei-paschi.png'],
    ['Conto Montepaschi', '/logos/monte-dei-paschi.png'],
    ['Conto TradeRepublic', '/logos/trade-republic.svg'],
    ['Moneyfarm', '/logos/moneyfarm.png'],
    ['Conto moneyfarm 2026', '/logos/moneyfarm.png'],
  ])('maps "%s" to %s', (name, expected) => {
    expect(bankLogoPath(name)).toBe(expected)
  })

  it('returns null for an unrecognized name', () => {
    expect(bankLogoPath('Conto Misterioso')).toBeNull()
  })

  it('returns null for empty, null or undefined names', () => {
    expect(bankLogoPath('')).toBeNull()
    expect(bankLogoPath(null)).toBeNull()
    expect(bankLogoPath(undefined)).toBeNull()
  })
})

describe('accountIcon', () => {
  it('maps a cash account to the cash icon', () => {
    expect(accountIcon(true)).toBe('bi-cash')
  })

  it('falls back to the bank icon for non-cash accounts', () => {
    expect(accountIcon(false)).toBe('bi-bank')
    expect(accountIcon(undefined)).toBe('bi-bank')
    expect(accountIcon(null)).toBe('bi-bank')
  })
})

describe('accountBadge', () => {
  it('returns a Contanti badge for cash accounts', () => {
    expect(accountBadge(true)?.label).toContain('Contanti')
    expect(accountBadge(true)?.class).toMatch(/bg-/)
  })

  it('returns a Banca badge for non-cash accounts, null only when the flag is missing', () => {
    expect(accountBadge(false)?.label).toContain('Banca')
    expect(accountBadge(false)?.class).toMatch(/bg-/)
    expect(accountBadge(undefined)).toBeNull()
    expect(accountBadge(null)).toBeNull()
  })
})
