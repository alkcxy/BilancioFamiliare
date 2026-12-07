import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalsList from '../views/withdrawals/WithdrawalsList.vue'
import type { Withdrawal } from '../types'

const mocks = vi.hoisted(() => ({
  getList: vi.fn(),
  destroy: vi.fn(),
  archive: vi.fn(),
}))

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { getList: mocks.getList, destroy: mocks.destroy, archive: mocks.archive },
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

function wd(id: number, remaining: number, account: Withdrawal['account'] = null): Withdrawal {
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
    auto: false,
    account_id: account?.id ?? null,
    account,
    user: { id: 1, name: 'Tester' },
    remaining,
    created_at: '',
    updated_at: '',
    url: `/withdrawals/${id}.json`,
  } as Withdrawal
}

function pageOf(list: Withdrawal[]) {
  return { items: list, page: 1, per_page: 30, total: list.length }
}

describe('WithdrawalsList', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('shows an Entrata column marking withdrawals linked to an income operation', async () => {
    mocks.getList.mockResolvedValue(pageOf([
      { ...wd(1, 70), income_linked: true },
      { ...wd(2, 12.5), income_linked: false },
    ]))
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.find('thead').text()).toContain('Entrata')
    const badges = wrapper.findAll('tbody .badge').map((b) => b.text())
    expect(badges).toContain('entrata collegata')
    expect(badges.filter((b) => b === 'entrata collegata').length).toBe(1)
  })

  it('shows a Remaining column with the formatted remaining amount', async () => {
    mocks.getList.mockResolvedValue(pageOf([wd(1, 70), wd(2, 12.5)]))
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Rimanenti')
    expect(wrapper.text()).toContain('70,00')
    expect(wrapper.text()).toContain('12,50')
  })

  it('marks open withdrawals as spendibile and exhausted ones (remaining 0) as esaurito', async () => {
    mocks.getList.mockResolvedValue(pageOf([wd(1, 70), wd(2, 0)]))
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    const badges = wrapper.findAll('.badge').map((b) => b.text())
    expect(badges).toContain('spendibile')
    expect(badges).toContain('esaurito')
    expect(wrapper.text()).toContain('70,00')
  })

  it('shows a Conto column with the account name and a badge distinguishing Contanti from Banca', async () => {
    mocks.getList.mockResolvedValue(pageOf([
      wd(1, 70, { id: 7, name: 'Contanti', iban: null, cash: true, description: null }),
      wd(2, 12.5, { id: 8, name: 'Conto UniCredit', iban: 'IT60', cash: false, description: null }),
    ]))
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Conto')
    expect(wrapper.text()).toContain('Contanti')
    expect(wrapper.text()).toContain('Conto UniCredit')
    const badges = wrapper.findAll('.badge').map((b) => b.text())
    expect(badges.some((b) => b.includes('Contanti'))).toBe(true)
    expect(badges.some((b) => b.includes('Banca'))).toBe(true)
  })

  it('paginates with the bar above and below the table', async () => {
    mocks.getList.mockImplementation((userId: number | undefined, page = 1) =>
      Promise.resolve({ withdrawals: [wd(page, 50)], page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.findAll('.pagination-bar').length).toBe(2)
    expect(mocks.getList).toHaveBeenCalledWith(undefined, 1)

    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith(undefined, 2)
    expect(wrapper.text()).toContain('Pagina 2 di 2')
  })

  it('shows the Archive button only on exhausted withdrawals and archives them', async () => {
    vi.stubGlobal('confirm', vi.fn(() => true))
    mocks.archive.mockResolvedValue({})
    mocks.getList.mockResolvedValueOnce(pageOf([wd(1, 70), wd(2, 0)]))
    mocks.getList.mockResolvedValue(pageOf([wd(1, 70)]))
    const wrapper = mount(WithdrawalsList, { global: GLOBAL_STUBS })
    await flushPromises()

    const archiveButtons = wrapper.findAll('button').filter((b) => b.text() === 'Archivia')
    expect(archiveButtons.length).toBe(1)

    await archiveButtons[0].trigger('click')
    await flushPromises()
    expect(mocks.archive).toHaveBeenCalledWith(2)
    expect(wrapper.text()).not.toContain('Prelievo 2')
  })
})
