import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountForm from '../views/accounts/AccountForm.vue'

const mocks = vi.hoisted(() => ({
  post: vi.fn().mockResolvedValue({ id: 9 }),
  put: vi.fn().mockResolvedValue({ id: 3 }),
  get: vi.fn(),
  getList: vi.fn().mockResolvedValue([{ id: 1, name: 'User One' }]),
  push: vi.fn(),
  route: { params: {} as Record<string, string> },
}))

vi.mock('vue-router', () => ({
  useRouter: () => ({ push: mocks.push }),
  useRoute: () => mocks.route,
}))

vi.mock('../services/accountService', () => ({
  accountService: { post: mocks.post, put: mocks.put, get: mocks.get },
}))

vi.mock('../services/userService', () => ({
  userService: { getList: mocks.getList },
}))

describe('AccountForm', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = {}
    mocks.post.mockResolvedValue({ id: 9 })
    mocks.put.mockResolvedValue({ id: 3 })
  })

  it('posts kind bank with the new fields by default', async () => {
    const wrapper = mount(AccountForm)
    await flushPromises()

    const select = wrapper.find('select#account-kind')
    expect(select.exists()).toBe(true)
    expect((select.element as HTMLSelectElement).value).toBe('bank')

    await wrapper.find('input#account-name').setValue('Conto Banca')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post).toHaveBeenCalledTimes(1)
    expect(mocks.post.mock.calls[0][0]).toEqual({
      name: 'Conto Banca', iban: null, kind: 'bank', allow_negative: false,
      opening_balance: 0, opening_date: '2027-01-01', user_id: null, description: null,
    })
    expect(mocks.push).toHaveBeenCalledWith('/accounts')
  })

  it('posts the optional description when filled', async () => {
    const wrapper = mount(AccountForm)
    await flushPromises()

    await wrapper.find('input#account-name').setValue('Conto Banca')
    await wrapper.find('textarea#account-description').setValue('Conto per le spese comuni')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post.mock.calls[0][0].description).toBe('Conto per le spese comuni')
  })

  it('posts kind cash when selected and owner/opening when set', async () => {
    const wrapper = mount(AccountForm)
    await flushPromises()

    await wrapper.find('input#account-name').setValue('Contanti')
    await wrapper.find('select#account-kind').setValue('cash')
    await wrapper.find('select#account-owner').setValue('1')
    await wrapper.find('input#account-opening-balance').setValue('150.50')
    await wrapper.find('input#account-opening-date').setValue('2026-06-01')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post.mock.calls[0][0]).toMatchObject({
      name: 'Contanti', kind: 'cash', user_id: 1, opening_balance: 150.5, opening_date: '2026-06-01',
    })
  })

  it('loads the account in edit mode and puts the full payload', async () => {
    mocks.route.params = { id: '3' }
    mocks.get.mockResolvedValue({
      id: 3, name: 'Contanti', iban: null, kind: 'cash', allow_negative: false,
      opening_balance: 100, opening_date: '2027-01-01', user_id: null, description: null,
      created_at: '', updated_at: '', url: '',
    })
    const wrapper = mount(AccountForm)
    await flushPromises()

    expect((wrapper.find('select#account-kind').element as HTMLSelectElement).value).toBe('cash')

    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.put).toHaveBeenCalledTimes(1)
    expect(mocks.put.mock.calls[0][1]).toMatchObject({ name: 'Contanti', kind: 'cash' })
  })
})
