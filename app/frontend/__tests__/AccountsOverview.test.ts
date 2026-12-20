import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import AccountsOverview from '../components/AccountsOverview.vue'

const SUMMARY = {
  accounts: [
    { id: 1, name: 'Conto UniCredit', kind: 'bank' as const, balance: 800 },
    { id: 2, name: 'Contanti', kind: 'cash' as const, balance: 200 },
    { id: 3, name: 'Vuoto', kind: 'investment' as const, balance: 0, last_activity_at: null },
    { id: 4, name: 'Broker fresco', kind: 'investment' as const, balance: 5200, last_activity_at: '2026-12-01' },
  ],
  total_balance: 1000,
  cash_balance: 200,
}

describe('AccountsOverview', () => {
  it('shows a card per account plus total and cash', () => {
    const wrapper = mount(AccountsOverview, { props: { summary: SUMMARY } })
    const text = wrapper.text()
    expect(text).toContain('Conto UniCredit')
    expect(text).toContain('Contanti')
    expect(text).toContain('Vuoto')
    expect(text).toContain('800,00')
    expect(text).toContain('200,00')
    expect(text).toContain('Totale')
    expect(text).toContain('1000,00')
    expect(text).toContain('🏦 Banca')
    expect(text).toContain('💵 Contanti')
    expect(text).toContain('📈 Investimento')
  })

  it('flags investment accounts with no recent activity as da aggiornare', () => {
    const wrapper = mount(AccountsOverview, { props: { summary: SUMMARY } })
    const text = wrapper.text()
    // Vuoto has last_activity_at null -> stale; Broker fresco is recent -> no badge
    expect(text).toContain('Ultimo agg.: mai')
    expect(text).toContain('da aggiornare')
    const badges = wrapper.findAll('.badge.text-bg-warning')
    expect(badges).toHaveLength(1)
  })

  it('lets the kind badge wrap inside the card when the account name is long', () => {
    const longNameSummary = {
      ...SUMMARY,
      accounts: [
        {
          id: 1,
          name: 'Conto corrente cointestato UniCredit con nome molto lungo',
          kind: 'bank' as const,
          balance: 800,
        },
      ],
    }
    const wrapper = mount(AccountsOverview, { props: { summary: longNameSummary } })
    const badge = wrapper.find('.badge.bg-secondary')
    expect(badge.exists()).toBe(true)
    const row = badge.element.parentElement
    expect(row?.className).toContain('d-flex')
    expect(row?.className).toContain('flex-wrap')
  })
})
