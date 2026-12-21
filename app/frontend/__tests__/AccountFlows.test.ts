import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountFlows from '../views/accounts/AccountFlows.vue'

const FLOWS = {
  year: 2026,
  month: null,
  years: [2026, 2025],
  between_accounts: [
    { from_id: 1, from_name: 'N26', to_id: 3, to_name: 'Contanti', amount: 500 },
    { from_id: 3, from_name: 'Contanti', to_id: 1, to_name: 'N26', amount: 100 },
  ],
  per_account: [
    { account_id: 1, name: 'N26', kind: 'bank', in: 1000, out: 600 },
    { account_id: 3, name: 'Contanti', kind: 'cash', in: 500, out: 100 },
  ],
}

const mocks = vi.hoisted(() => ({ flows: vi.fn() }))

vi.mock('../services/accountService', () => ({
  accountService: { flows: mocks.flows },
}))

function strokeWidthOf(wrapper: ReturnType<typeof mount>, testid: string): number {
  return parseFloat(wrapper.get(`[data-testid="${testid}"]`).attributes('stroke-width') ?? '0')
}

describe('AccountFlows', () => {
  beforeEach(() => {
    mocks.flows.mockResolvedValue(FLOWS)
  })

  it('renders the flow diagram: account nodes, arrows between accounts and in/out arrows', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()

    // account nodes with their names
    expect(wrapper.get('[data-testid="flow-node-1"]').text()).toContain('N26')
    expect(wrapper.get('[data-testid="flow-node-3"]').text()).toContain('Contanti')

    // arrows between accounts, with stroke width proportional to the amount
    const big = strokeWidthOf(wrapper, 'flow-link-1-3')
    const small = strokeWidthOf(wrapper, 'flow-link-3-1')
    expect(big).toBeGreaterThan(small)

    // in/out arrows per account, widest for the largest value (in 1000)
    const inArrow = strokeWidthOf(wrapper, 'flow-in-1')
    const outArrow = strokeWidthOf(wrapper, 'flow-out-1')
    expect(inArrow).toBeGreaterThanOrEqual(big)
    expect(outArrow).toBeGreaterThan(0)
    expect(wrapper.get('[data-testid="flow-in-1"]').attributes('stroke')).toBe('#198754')
    expect(wrapper.get('[data-testid="flow-out-1"]').attributes('stroke')).toBe('#dc3545')
    expect(wrapper.get('[data-testid="flow-link-1-3"]').attributes('stroke')).toBe('#0d6efd')

    // precise values still available in the pairs table, in the tooltips and
    // as labels on the arrows
    expect(wrapper.text()).toContain('500,00')
    expect(wrapper.get('[data-testid="flow-link-1-3"]').find('title').text()).toContain('N26 → Contanti')
    expect(wrapper.get('[data-testid="flow-link-label-1-3"]').text()).toContain('500,00')
    expect(wrapper.get('[data-testid="flow-link-label-3-1"]').text()).toContain('100,00')
    expect(wrapper.get('[data-testid="flow-in-1-label"]').text()).toContain('1000,00')
    expect(wrapper.get('[data-testid="flow-out-1-label"]').text()).toContain('600,00')
  })

  it('shows the empty state when the period has no flows', async () => {
    mocks.flows.mockResolvedValue({ ...FLOWS, between_accounts: [], per_account: [
      { account_id: 1, name: 'N26', kind: 'bank', in: 0, out: 0 },
    ] })
    const wrapper = mount(AccountFlows)
    await flushPromises()
    expect(wrapper.text()).toContain('Nessun flusso nel periodo')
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
