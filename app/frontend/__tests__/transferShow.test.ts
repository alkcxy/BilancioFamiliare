import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import TransferShow from '../views/transfers/TransferShow.vue'

const mocks = vi.hoisted(() => ({
  get: vi.fn(),
  destroy: vi.fn(),
  route: { params: { id: '7' } as Record<string, string> },
  push: vi.fn(),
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

vi.mock('../services/transferService', () => ({
  transferService: { get: mocks.get, destroy: mocks.destroy },
}))

const BASE_TRANSFER = {
  id: 7,
  from_account_id: 1,
  to_account_id: 2,
  adjustment: false,
  amount: 350,
  date: '2026-12-26',
  year: 2026,
  month: 12,
  day: 26,
  note: 'versamento',
  from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
  to_account: { id: 2, name: 'Moneyfarm', kind: 'investment' },
  user: { id: 1, name: 'Tester' },
  type: { id: 3, name: 'Investimenti' },
  source_movement_id: null,
  created_at: '',
  updated_at: '',
}

describe('TransferShow', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = { id: '7' }
  })

  it('shows the transfer sides, amount, user and category', async () => {
    mocks.get.mockResolvedValue({ ...BASE_TRANSFER })
    const wrapper = mount(TransferShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Trasferimento numero 7')
    expect(wrapper.text()).toContain('Conto UniCredit')
    expect(wrapper.text()).toContain('Moneyfarm')
    expect(wrapper.text()).toContain('350,00')
    expect(wrapper.text()).toContain('Tester')
    expect(wrapper.text()).toContain('Investimenti')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/7/edit')
  })

  it('titles one-side rows as adjustment and hides the duplicate button', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_TRANSFER,
      adjustment: true,
      from_account_id: null,
      from_account: null,
      type: null,
    })
    const wrapper = mount(TransferShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Aggiustamento numero 7')
    expect(wrapper.text()).toContain('— (esterno)')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs.some((h) => h?.startsWith('/transfers/new'))).toBe(false)
  })

  it('shows the recurrence card with realized occurrences and suppressed dates', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_TRANSFER,
      repeat: 1,
      realized: [{ id: 8, date: '2027-01-26' }],
      suppressed: ['2027-02-26'],
    })
    const wrapper = mount(TransferShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza')
    expect(wrapper.text()).toContain('Occorrenze create dalla ricorrenza')
    expect(wrapper.text()).toContain('Date rimosse:')
    expect(wrapper.text()).toContain('26/02/2027')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/8')
  })

  it('hides the recurrence card when the rule is deactivated', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_TRANSFER,
      repeat: 0,
      realized: [{ id: 8, date: '2027-01-26' }],
      suppressed: ['2027-02-26'],
    })
    const wrapper = mount(TransferShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).not.toContain('Ricorrenza')
  })

  it('links a realized occurrence to its master', async () => {
    mocks.get.mockResolvedValue({ ...BASE_TRANSFER, source_movement_id: 3 })
    const wrapper = mount(TransferShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Creato dalla ricorrenza del')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/3')
  })

  it('destroys the transfer and returns to the list', async () => {
    mocks.get.mockResolvedValue({ ...BASE_TRANSFER })
    mocks.destroy.mockResolvedValue(undefined)
    vi.stubGlobal('confirm', vi.fn(() => true))
    const wrapper = mount(TransferShow, { global: GLOBAL_STUBS })
    await flushPromises()

    await wrapper.find('button.btn-danger').trigger('click')
    await flushPromises()
    expect(mocks.destroy).toHaveBeenCalledWith(7)
    expect(mocks.push).toHaveBeenCalledWith('/transfers')
    vi.unstubAllGlobals()
  })
})
