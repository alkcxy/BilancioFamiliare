import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalsAll from '../views/withdrawals/WithdrawalsAll.vue'
import type { Withdrawal } from '../types'

const mocks = vi.hoisted(() => ({
  getAll: vi.fn(),
  destroy: vi.fn(),
  archive: vi.fn(),
}))

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { getAll: mocks.getAll, destroy: mocks.destroy, archive: mocks.archive },
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

function wd(id: number, opts: { complete?: boolean; archive?: boolean; remaining?: number }): Withdrawal {
  return {
    id,
    amount: 100,
    date: '2026-01-10',
    note: `Prelievo ${id}`,
    year: 2026,
    month: 1,
    day: 10,
    user_id: 1,
    complete: opts.complete ?? false,
    archive: opts.archive ?? false,
    user: { id: 1, name: 'Tester' },
    remaining: opts.remaining ?? 100,
    created_at: '',
    updated_at: '',
    url: `/withdrawals/${id}.json`,
  } as Withdrawal
}

function pageOf(list: Withdrawal[]) {
  return { withdrawals: list, page: 1, per_page: 30, total: list.length }
}

describe('WithdrawalsAll', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.stubGlobal('confirm', vi.fn(() => true))
    mocks.archive.mockResolvedValue({})
  })

  it('distinguishes open withdrawals (remaining shown) from completed ones', async () => {
    mocks.getAll.mockResolvedValue(pageOf([wd(1, { remaining: 50 }), wd(2, { complete: true, remaining: 0 })]))
    const wrapper = mount(WithdrawalsAll, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('spendibile')
    expect(wrapper.text()).toContain('50,00')
    expect(wrapper.text()).toContain('speso')
  })

  it('shows the Archive button on completed or exhausted, not-yet-archived withdrawals', async () => {
    mocks.getAll.mockResolvedValue(pageOf([
      wd(1, { remaining: 50 }),
      wd(2, { complete: true, remaining: 0 }),
      wd(3, { complete: true, archive: true, remaining: 0 }),
      wd(4, { complete: false, remaining: 0 }), // exhausted but flag not set
      wd(5, { complete: false, remaining: 10 }),
    ]))
    const wrapper = mount(WithdrawalsAll, { global: GLOBAL_STUBS })
    await flushPromises()

    const archiveButtons = wrapper.findAll('button').filter((b) => b.text() === 'Archivia')
    expect(archiveButtons.length).toBe(2) // ids 2 and 4
  })

  it('archives a completed withdrawal and removes its row from the list', async () => {
    mocks.getAll.mockResolvedValueOnce(pageOf([wd(1, { remaining: 50 }), wd(2, { complete: true, remaining: 0 })]))
    mocks.getAll.mockResolvedValue(pageOf([wd(1, { remaining: 50 })]))
    const wrapper = mount(WithdrawalsAll, { global: GLOBAL_STUBS })
    await flushPromises()

    const archiveButton = wrapper.findAll('button').find((b) => b.text() === 'Archivia')!
    await archiveButton.trigger('click')
    await flushPromises()

    expect(mocks.archive).toHaveBeenCalledWith(2)
    await flushPromises()
    expect(wrapper.text()).not.toContain('Prelievo 2')
    expect(wrapper.text()).not.toContain('Prelievo 2')
    expect(wrapper.text()).toContain('Prelievo 1')
  })
})
