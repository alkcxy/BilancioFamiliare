import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountForm from '../views/accounts/AccountForm.vue'

const mocks = vi.hoisted(() => ({
  post: vi.fn().mockResolvedValue({ id: 9 }),
  put: vi.fn().mockResolvedValue({ id: 3 }),
  get: vi.fn(),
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

describe('AccountForm cash checkbox', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = {}
    mocks.post.mockResolvedValue({ id: 9 })
    mocks.put.mockResolvedValue({ id: 3 })
  })

  it('shows an unchecked Contanti checkbox by default and posts cash: false', async () => {
    const wrapper = mount(AccountForm)
    await flushPromises()

    const checkbox = wrapper.find('input#account-cash')
    expect(checkbox.exists()).toBe(true)
    expect((checkbox.element as HTMLInputElement).checked).toBe(false)

    await wrapper.find('input#account-name').setValue('Conto Banca')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post).toHaveBeenCalledTimes(1)
    expect(mocks.post.mock.calls[0][0]).toEqual({ name: 'Conto Banca', iban: null, cash: false, description: null })
    expect(mocks.push).toHaveBeenCalledWith('/accounts')
  })

  it('posts the optional description when filled', async () => {
    const wrapper = mount(AccountForm)
    await flushPromises()

    await wrapper.find('input#account-name').setValue('Conto Banca')
    await wrapper.find('textarea#account-description').setValue('Conto per le spese comuni')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post.mock.calls[0][0]).toEqual({ name: 'Conto Banca', iban: null, cash: false, description: 'Conto per le spese comuni' })
  })

  it('posts cash: true when the Contanti checkbox is checked', async () => {
    const wrapper = mount(AccountForm)
    await flushPromises()

    await wrapper.find('input#account-name').setValue('Contanti')
    await wrapper.find('input#account-cash').setValue(true)
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post.mock.calls[0][0]).toEqual({ name: 'Contanti', iban: null, cash: true, description: null })
  })

  it('pre-checks the checkbox in edit mode for a cash account', async () => {
    mocks.route.params = { id: '3' }
    mocks.get.mockResolvedValue({ id: 3, name: 'Contanti', iban: null, cash: true, description: null, created_at: '', updated_at: '', url: '' })
    const wrapper = mount(AccountForm)
    await flushPromises()

    const checkbox = wrapper.find('input#account-cash')
    expect((checkbox.element as HTMLInputElement).checked).toBe(true)

    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.put).toHaveBeenCalledTimes(1)
    expect(mocks.put.mock.calls[0][1]).toEqual({ name: 'Contanti', iban: null, cash: true, description: null })
  })
})
