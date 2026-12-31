import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import AccountsOverview from '../components/AccountsOverview.vue'

const RECENT_ACTIVITY = new Date(Date.now() - 5 * 86_400_000).toISOString().slice(0, 10)

const SUMMARY = {
  accounts: [
    { id: 1, name: 'Conto UniCredit', kind: 'bank' as const, balance: 800 },
    { id: 2, name: 'Contanti', kind: 'cash' as const, balance: 200 },
    { id: 3, name: 'Vuoto', kind: 'investment' as const, balance: 0, last_activity_at: null },
    { id: 4, name: 'Broker fresco', kind: 'investment' as const, balance: 5200, last_activity_at: RECENT_ACTIVITY },
  ],
  total_balance: 6200,
  cash_balance: 200,
  totals_by_kind: { bank: 800, cash: 200, investment: 5200 },
}

describe('AccountsOverview', () => {
  it('shows a card per account plus the grand total', () => {
    const wrapper = mount(AccountsOverview, { props: { summary: SUMMARY } })
    const text = wrapper.text()
    expect(text).toContain('Conto UniCredit')
    expect(text).toContain('Contanti')
    expect(text).toContain('Vuoto')
    expect(text).toContain('800,00')
    expect(text).toContain('200,00')
    expect(text).toContain('Totale')
    expect(text).toContain('6200,00')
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

  it('shows the totals grouped by account kind', () => {
    const wrapper = mount(AccountsOverview, { props: { summary: SUMMARY } })
    const totals = wrapper.get('[data-testid="kind-totals"]')
    expect(totals.text()).toContain('🏦 Banca')
    expect(totals.text()).toContain('800,00')
    expect(totals.text()).toContain('💵 Contanti')
    expect(totals.text()).toContain('200,00')
    expect(totals.text()).toContain('📈 Investimento')
    expect(totals.text()).toContain('5200,00')
  })

  it('shows 0,00 for every kind total of zero', () => {
    const zeroSummary = { ...SUMMARY, total_balance: 0, totals_by_kind: { bank: 0, cash: 0, investment: 0 } }
    const wrapper = mount(AccountsOverview, { props: { summary: zeroSummary } })
    const boxes = wrapper.get('[data-testid="kind-totals"]').findAll('.col-6')
    expect(boxes).toHaveLength(4)
    const labels = ['🏦 Banca', '💵 Contanti', '📈 Investimento', 'Totale']
    boxes.forEach((box, i) => {
      expect(box.text()).toContain(labels[i])
      expect(box.text()).toContain('0,00')
    })
  })

  it('draws the grand total last, in a totals subsection separate from the account boxes', () => {
    const wrapper = mount(AccountsOverview, { props: { summary: SUMMARY } })
    const accounts = wrapper.get('[data-testid="account-boxes"]')
    expect(accounts.text()).not.toContain('Totale')
    const section = wrapper.get('[data-testid="totals-section"]')
    expect(section.text()).toContain('Totali')
    const boxes = section.findAll('.col-6')
    expect(boxes).toHaveLength(4)
    expect(boxes[3].text()).toContain('Totale')
    expect(boxes[3].text()).toContain('6200,00')
    // the totals subsection comes after the account boxes
    const html = wrapper.html()
    expect(html.indexOf('data-testid="account-boxes"')).toBeLessThan(html.indexOf('data-testid="totals-section"'))
  })

  it('applies flex-wrap to the account name and badge row so the badge can wrap inside the card', () => {
    const longNameSummary = {
      ...SUMMARY,
      accounts: [
        { ...SUMMARY.accounts[0], name: 'Conto corrente cointestato UniCredit con nome molto lungo' },
      ],
    }
    const wrapper = mount(AccountsOverview, { props: { summary: longNameSummary } })
    const badge = wrapper.get('.badge.bg-secondary')
    expect(badge.element.parentElement?.classList.contains('flex-wrap')).toBe(true)
  })
})
