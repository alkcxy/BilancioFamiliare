import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalsArchive from '../views/withdrawals/WithdrawalsArchive.vue'
import type { Withdrawal } from '../types'

const mocks = vi.hoisted(() => ({
  getArchive: vi.fn(),
  destroy: vi.fn(),
}))

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { getArchive: mocks.getArchive, destroy: mocks.destroy },
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

function wd(id: number): Withdrawal {
  return {
    id,
    amount: 100,
    date: '2026-01-10',
    note: `Prelievo ${id}`,
    year: 2026,
    month: 1,
    day: 10,
    user_id: 1,
    complete: true,
    archive: true,
    user: { id: 1, name: 'Tester' },
    remaining: 0,
    created_at: '',
    updated_at: '',
    url: `/withdrawals/${id}.json`,
  } as Withdrawal
}

function pageOf(list: Withdrawal[]) {
  return { withdrawals: list, page: 1, per_page: 30, total: list.length }
}

describe('WithdrawalsArchive', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('marks rows as archiviato, not speso/spendibile', async () => {
    mocks.getArchive.mockResolvedValue(pageOf([wd(1), wd(2)]))
    const wrapper = mount(WithdrawalsArchive, { global: GLOBAL_STUBS })
    await flushPromises()

    const badges = wrapper.findAll('.badge').map((b) => b.text())
    expect(badges).toEqual(['archiviato', 'archiviato'])
    expect(wrapper.text()).not.toContain('speso')
    expect(wrapper.text()).not.toContain('spendibile')
  })
})
