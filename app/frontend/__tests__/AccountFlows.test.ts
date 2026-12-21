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
    { account_id: 1, name: 'N26', kind: 'bank', balance: 900, in: 1000, out: 600 },
    { account_id: 3, name: 'Contanti', kind: 'cash', balance: 250, in: 500, out: 100 },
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

    // account nodes with their names and the available balance inside the circle
    expect(wrapper.get('[data-testid="flow-node-1"]').text()).toContain('N26')
    expect(wrapper.get('[data-testid="flow-node-1"]').text()).toContain('900 €')
    expect(wrapper.get('[data-testid="flow-node-3"]').text()).toContain('Contanti')
    expect(wrapper.get('[data-testid="flow-node-3"]').text()).toContain('250 €')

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

    // precise values still available in the pairs table
    expect(wrapper.text()).toContain('500,00')
  })

  it('separates opposite flows between the same pair of accounts', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()
    const d1 = wrapper.get('[data-testid="flow-link-1-3"]').attributes('d') ?? ''
    const d2 = wrapper.get('[data-testid="flow-link-3-1"]').attributes('d') ?? ''
    expect(d1).not.toBe(d2)
    const control = (d: string) => {
      const m = d.match(/Q ([\d.-]+) ([\d.-]+)/)
      return { x: Number(m![1]), y: Number(m![2]) }
    }
    const c1 = control(d1)
    const c2 = control(d2)
    // the two control points sit on opposite sides: about 2 * BOW apart
    expect(Math.hypot(c1.x - c2.x, c1.y - c2.y)).toBeGreaterThan(60)
  })

  it('shows the exact amount in a tooltip on hover and hides it on leave', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()
    expect(wrapper.find('.flow-tooltip').exists()).toBe(false)

    const arrow = wrapper.get('[data-testid="flow-link-1-3"]')
    await arrow.trigger('mouseenter')
    const tooltip = wrapper.get('.flow-tooltip')
    expect(tooltip.text()).toContain('N26 → Contanti')
    expect(tooltip.text()).toContain('500,00')

    await arrow.trigger('mouseleave')
    expect(wrapper.find('.flow-tooltip').exists()).toBe(false)

    const inArrow = wrapper.get('[data-testid="flow-in-1"]')
    await inArrow.trigger('mouseenter')
    expect(wrapper.get('.flow-tooltip').text()).toContain('Entrate N26')
    expect(wrapper.get('.flow-tooltip').text()).toContain('1000,00')
  })

  it('shows the exact balance in a tooltip when hovering an account node', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()
    const node = wrapper.get('[data-testid="flow-node-1"]')
    await node.trigger('mouseenter')
    const tooltip = wrapper.get('.flow-tooltip')
    expect(tooltip.text()).toContain('N26')
    expect(tooltip.text()).toContain('900,00')
    await node.trigger('mouseleave')
    expect(wrapper.find('.flow-tooltip').exists()).toBe(false)
  })

  it('shows the empty state when the period has no flows', async () => {
    mocks.flows.mockResolvedValue({ ...FLOWS, between_accounts: [], per_account: [
      { account_id: 1, name: 'N26', kind: 'bank', balance: 0, in: 0, out: 0 },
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

  it('reloads the flows when the year changes', async () => {
    const wrapper = mount(AccountFlows)
    await flushPromises()
    await wrapper.get('[data-testid="flows-year"]').setValue('2025')
    await flushPromises()
    expect(mocks.flows).toHaveBeenLastCalledWith({ year: 2025, month: undefined })
  })

  it('does not draw in/out arrows for accounts with zero flows', async () => {
    mocks.flows.mockResolvedValue({
      ...FLOWS,
      between_accounts: [{ from_id: 1, from_name: 'N26', to_id: 3, to_name: 'Contanti', amount: 500 }],
      per_account: [
        { account_id: 1, name: 'N26', kind: 'bank', balance: 900, in: 1000, out: 600 },
        { account_id: 2, name: 'Conto fermo', kind: 'bank', balance: 0, in: 0, out: 0 },
        { account_id: 3, name: 'Contanti', kind: 'cash', balance: 250, in: 500, out: 100 },
      ],
    })
    const wrapper = mount(AccountFlows)
    await flushPromises()
    // the diagram is rendered and the zero account still appears as a node
    expect(wrapper.find('[data-testid="flow-node-1"]').exists()).toBe(true)
    expect(wrapper.find('[data-testid="flow-node-2"]').exists()).toBe(true)
    // but no phantom arrows for it
    expect(wrapper.find('[data-testid="flow-in-2"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="flow-out-2"]').exists()).toBe(false)
    expect(wrapper.find('[data-testid="flow-link-1-2"]').exists()).toBe(false)
  })

  it('shows an error alert when the request fails', async () => {
    mocks.flows.mockRejectedValue(new Error('boom'))
    const wrapper = mount(AccountFlows)
    await flushPromises()
    expect(wrapper.text()).toContain('Errore')
  })
})
