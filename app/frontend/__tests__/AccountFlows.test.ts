import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountFlows from '../views/accounts/AccountFlows.vue'

const FLOWS = {
  year: 2026,
  month: null,
  years: [2026, 2025],
  between_accounts: [
    { from_id: 1, from_name: 'N26', to_id: 3, to_name: 'Contanti', amount: 500 },
  ],
  per_account: [
    { account_id: 1, name: 'N26', kind: 'bank', in: 1000, out: 300 },
    { account_id: 3, name: 'Contanti', kind: 'cash', in: 500, out: 0 },
  ],
}

const mocks = vi.hoisted(() => ({ flows: vi.fn() }))

vi.mock('../services/accountService', () => ({
  accountService: { flows: mocks.flows },
}))

vi.mock('../components/charts/BarChart.vue', () => ({
  default: { name: 'BarChart', props: ['data'], template: '<div class="bar-stub" />' },
}))

describe('AccountFlows', () => {
  beforeEach(() => {
    mocks.flows.mockResolvedValue(FLOWS)
  })

  it('renders the per-account chart, the between-accounts chart and the pairs table', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()
    const charts = wrapper.findAllComponents({ name: 'BarChart' })
    expect(charts).toHaveLength(2)
    const perAccount = charts[0].props('data')
    expect(perAccount.labels).toEqual(['N26', 'Contanti'])
    expect(perAccount.datasets.map((d: { label: string }) => d.label)).toEqual(['Entrate', 'Uscite'])
    expect(perAccount.datasets[0].data).toEqual([1000, 500])
    const between = charts[1].props('data')
    expect(between.labels).toEqual(['N26 → Contanti'])
    expect(between.datasets[0].data).toEqual([500])
    expect(wrapper.text()).toContain('500,00')
  })

  it('reloads the flows when the period changes', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()
    await wrapper.get('[data-testid="flows-month"]').setValue('3')
    await flushPromises()
    expect(mocks.flows).toHaveBeenLastCalledWith({ year: expect.any(Number), month: 3 })
  })

  it('shows an error alert when the request fails', async () => {
    mocks.flows.mockRejectedValue(new Error('boom'))
    const wrapper = mount(AccountFlows)
    await flushPromises()
    expect(wrapper.text()).toContain('Errore')
  })
})
