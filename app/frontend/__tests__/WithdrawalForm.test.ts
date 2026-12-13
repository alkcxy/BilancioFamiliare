import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import WithdrawalForm from '../views/withdrawals/WithdrawalForm.vue'

const mocks = vi.hoisted(() => ({
  wdPost: vi.fn().mockResolvedValue({ id: 42 }),
  wdPut: vi.fn().mockResolvedValue({ id: 5 }),
  wdGet: vi.fn(),
  push: vi.fn(),
  route: { params: {} as Record<string, string> },
}))

vi.mock('vue-router', () => ({
  useRouter: () => ({ push: mocks.push }),
  useRoute: () => mocks.route,
}))

vi.mock('../stores/auth', () => ({
  useAuthStore: () => ({ currentUser: { id: 1, name: 'Tester', email: 't@t.com' } }),
}))

vi.mock('../services/userService', () => ({
  userService: {
    getList: () =>
      Promise.resolve([{ id: 1, name: 'Tester', email: 't@t.com', blocked: false, created_at: '', updated_at: '', url: '' }]),
  },
}))

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { post: mocks.wdPost, put: mocks.wdPut, get: mocks.wdGet },
}))

vi.mock('../services/accountService', () => ({
  accountService: {
    getList: () =>
      Promise.resolve([
        { id: 7, name: 'Contanti', iban: null, kind: 'cash', created_at: '', updated_at: '', url: '' },
        { id: 8, name: 'Conto UniCredit', iban: 'IT60', kind: 'bank', created_at: '', updated_at: '', url: '' },
      ]),
  },
}))

const EXISTING_WITHDRAWAL = {
  id: 5,
  amount: 120,
  date: '2026-01-10',
  note: 'vecchio',
  year: 2026,
  month: 1,
  day: 10,
  user_id: 1,
  complete: false,
  archive: false,
  auto: false,
  account_id: 7,
  account: { id: 7, name: 'Contanti', iban: null, kind: 'cash' },
  user: { id: 1, name: 'Tester' },
  operations: [],
  remaining: 120,
  created_at: '',
  updated_at: '',
  url: '/withdrawals/5.json',
}

describe('WithdrawalForm account select', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = {}
    mocks.wdPost.mockResolvedValue({ id: 42 })
    mocks.wdPut.mockResolvedValue({ id: 5 })
  })

  it('renders an optional account select with an empty choice and sends account_id on submit', async () => {
    const wrapper = mount(WithdrawalForm)
    await flushPromises()

    const select = wrapper.find('select#wd-account')
    expect(select.exists()).toBe(true)
    const options = select.findAll('option')
    expect(options.length).toBe(3) // empty + 2 accounts
    expect(options[0].text()).toBe('Nessun conto')

    await wrapper.find('input#wd-amount').setValue(100)
    await select.setValue('7')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.wdPost).toHaveBeenCalledTimes(1)
    const payload = mocks.wdPost.mock.calls[0][0]
    expect(payload.account_id).toBe(7)
    expect(payload.amount).toBe(100)
    expect(mocks.push).toHaveBeenCalledWith('/withdrawals/42')
  })

  it('sends account_id null when the empty option is selected', async () => {
    const wrapper = mount(WithdrawalForm)
    await flushPromises()

    await wrapper.find('input#wd-amount').setValue(50)
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.wdPost).toHaveBeenCalledTimes(1)
    expect(mocks.wdPost.mock.calls[0][0].account_id).toBeNull()
  })

  it('shows the server error and does not navigate when the save fails', async () => {
    mocks.wdPost.mockRejectedValue(new Error('obbligatoria per un aggiustamento'))
    const wrapper = mount(WithdrawalForm)
    await flushPromises()

    await wrapper.find('input#wd-amount').setValue(50)
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.wdPost).toHaveBeenCalledTimes(1)
    expect(wrapper.text()).toContain('obbligatoria per un aggiustamento')
    expect(mocks.push).not.toHaveBeenCalled()
  })

  it('pre-fills the account in edit mode and keeps it on update', async () => {
    mocks.route.params = { id: '5' }
    mocks.wdGet.mockResolvedValue(EXISTING_WITHDRAWAL)
    const wrapper = mount(WithdrawalForm)
    await flushPromises()

    const select = wrapper.find('select#wd-account')
    expect((select.element as HTMLSelectElement).value).toBe('7')

    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.wdPut).toHaveBeenCalledTimes(1)
    expect(mocks.wdPut.mock.calls[0][0]).toBe('5')
    expect(mocks.wdPut.mock.calls[0][1].account_id).toBe(7)
  })
})
