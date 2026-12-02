import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalsList from '../views/withdrawals/WithdrawalsList.vue'
import type { Withdrawal } from '../types'

const mocks = vi.hoisted(() => ({
  getList: vi.fn(),
  destroy: vi.fn(),
}))

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { getList: mocks.getList, destroy: mocks.destroy },
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

function wd(id: number, remaining: number): Withdrawal {
  return {
    id,
    amount: 100,
    date: '2026-01-10',
    note: `Prelievo ${id}`,
    year: 2026,
    month: 1,
    day: 10,
    user_id: 1,
    complete: false,
    archive: false,
    user: { id: 1, name: 'Tester' },
    remaining,
    created_at: '',
    updated_at: '',
    url: `/withdrawals/${id}.json`,
  } as Withdrawal
}

describe('WithdrawalsList', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('shows a Remaining column with the formatted remaining amount', async () => {
    mocks.getList.mockResolvedValue([wd(1, 70), wd(2, 12.5)])
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Rimanenti')
    expect(wrapper.text()).toContain('70,00')
    expect(wrapper.text()).toContain('12,50')
  })

  it('marks exhausted withdrawals (remaining 0) with a badge', async () => {
    mocks.getList.mockResolvedValue([wd(1, 70), wd(2, 0)])
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('esaurito')
    const badges = wrapper.findAll('.badge')
    expect(badges.length).toBe(1)
    expect(badges[0].text()).toBe('esaurito')
  })
})
