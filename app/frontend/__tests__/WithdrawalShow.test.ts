import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalShow from '../views/withdrawals/WithdrawalShow.vue'

const mocks = vi.hoisted(() => ({
  get: vi.fn(),
  route: { params: { id: '3' } as Record<string, string> },
}))

vi.mock('vue-router', () => ({
  useRoute: () => mocks.route,
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { get: mocks.get },
}))

const WITHDRAWAL = {
  id: 3,
  amount: 200,
  date: '2026-01-10',
  note: 'Contanti',
  year: 2026,
  month: 1,
  day: 10,
  user_id: 1,
  complete: false,
  archive: false,
  user: { id: 1, name: 'Tester' },
  created_at: '',
  updated_at: '',
  url: '/withdrawals/3.json',
  remaining: 150,
  operations: [
    { id: 11, date: '2026-01-11', sign: '-', amount: 30, note: 'Spesa' },
    { id: 12, date: '2026-01-12', sign: '-', amount: 20, note: 'Bar' },
  ],
}

describe('WithdrawalShow', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.get.mockResolvedValue(WITHDRAWAL)
  })

  it('lists the linked operations with links to their pages', async () => {
    const wrapper = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(mocks.get).toHaveBeenCalledWith('3')
    const text = wrapper.text()
    expect(text).toContain('Spesa')
    expect(text).toContain('Bar')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/11')
    expect(hrefs).toContain('/operations/12')
  })

  it('shows amount, linked spending total and remaining', async () => {
    const wrapper = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()

    const text = wrapper.text()
    expect(text).toContain('Rimanenti')
    expect(text).toContain('150,00')
    expect(text).toContain('50,00') // 30 + 20 linked operations
  })

  it('shows an explicit message when no operation is linked', async () => {
    mocks.get.mockResolvedValue({ ...WITHDRAWAL, operations: [] })
    const wrapper = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Nessuna operazione collegata')
  })
})
