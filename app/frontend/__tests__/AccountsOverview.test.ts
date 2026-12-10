import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import AccountsOverview from '../components/AccountsOverview.vue'

const SUMMARY = {
  accounts: [
    { id: 1, name: 'Conto UniCredit', kind: 'bank' as const, balance: 800 },
    { id: 2, name: 'Contanti', kind: 'cash' as const, balance: 200 },
    { id: 3, name: 'Vuoto', kind: 'investment' as const, balance: 0 },
  ],
  total_balance: 1000,
  cash_balance: 200,
}

describe('AccountsOverview', () => {
  it('shows a card per account plus total and cash', () => {
    const wrapper = mount(AccountsOverview, {
      props: { summary: SUMMARY },
      global: { stubs: { DoughnutChart: true } },
    })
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

  it('passes only non-zero accounts to the pie chart', () => {
    const wrapper = mount(AccountsOverview, {
      props: { summary: SUMMARY },
      global: { stubs: { DoughnutChart: { name: 'DoughnutChart', template: '<div />', props: ['data'] } } },
    })
    const chart = wrapper.findComponent({ name: 'DoughnutChart' })
    expect(chart.exists()).toBe(true)
    const data = chart.props('data')
    expect(data.labels).toEqual(['Conto UniCredit', 'Contanti'])
    expect(data.datasets[0].data).toEqual([800, 200])
  })

  it('shows a placeholder when every balance is zero', () => {
    const wrapper = mount(AccountsOverview, {
      props: { summary: { accounts: [{ id: 1, name: 'Vuoto', kind: 'bank' as const, balance: 0 }], total_balance: 0, cash_balance: 0 } },
      global: { stubs: { DoughnutChart: true } },
    })
    expect(wrapper.text()).toContain('Nessun saldo da mostrare nel grafico.')
  })
})
