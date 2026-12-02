import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalShow from '../views/withdrawals/WithdrawalShow.vue'

const mocks = vi.hoisted(() => ({
  get: vi.fn(),
  archive: vi.fn(),
  push: vi.fn(),
  route: { params: { id: '3' } as Record<string, string> },
}))

vi.mock('vue-router', () => ({
  useRoute: () => mocks.route,
  useRouter: () => ({ push: mocks.push }),
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { get: mocks.get, archive: mocks.archive },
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
    vi.stubGlobal('confirm', vi.fn(() => true))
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
    mocks.get.mockResolvedValue({
      ...WITHDRAWAL,
      operations: [
        ...WITHDRAWAL.operations,
        { id: 13, date: '2026-01-13', sign: '+', amount: 10, note: 'Rimborso' },
      ],
    })
    const wrapper = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()

    const text = wrapper.text()
    expect(text).toContain('Rimanenti')
    expect(text).toContain('150,00')
    expect(text).toContain('50,00') // 30 + 20 linked expenses; the +10 refund is not spending
    expect(text).not.toContain('60,00')
  })

  it('shows an explicit message when no operation is linked', async () => {
    mocks.get.mockResolvedValue({ ...WITHDRAWAL, operations: [] })
    const wrapper = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Nessuna operazione collegata')
  })

  it('shows the Archive button on completed or exhausted, not-yet-archived withdrawals', async () => {
    mocks.get.mockResolvedValue({ ...WITHDRAWAL, complete: false, remaining: 150 })
    const open = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(open.findAll('button').some((b) => b.text() === 'Archivia')).toBe(false)
    open.unmount()

    mocks.get.mockResolvedValue({ ...WITHDRAWAL, complete: true, archive: false })
    const completed = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(completed.findAll('button').some((b) => b.text() === 'Archivia')).toBe(true)
    completed.unmount()

    mocks.get.mockResolvedValue({ ...WITHDRAWAL, complete: false, archive: false, remaining: 0, operations: [] })
    const exhausted = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(exhausted.findAll('button').some((b) => b.text() === 'Archivia')).toBe(true)
    exhausted.unmount()

    mocks.get.mockResolvedValue({ ...WITHDRAWAL, complete: true, archive: true })
    const archived = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(archived.findAll('button').some((b) => b.text() === 'Archivia')).toBe(false)
  })

  it('archives a completed withdrawal and navigates to the archive list', async () => {
    mocks.get.mockResolvedValue({ ...WITHDRAWAL, complete: true, archive: false })
    mocks.archive.mockResolvedValue({})
    const wrapper = mount(WithdrawalShow, { global: GLOBAL_STUBS })
    await flushPromises()

    const button = wrapper.findAll('button').find((b) => b.text() === 'Archivia')!
    await button.trigger('click')
    await flushPromises()

    expect(mocks.archive).toHaveBeenCalledWith(3)
    expect(mocks.push).toHaveBeenCalledWith('/withdrawals/archive')
  })
})
