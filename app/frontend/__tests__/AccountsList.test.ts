import { describe, it, expect, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountsList from '../views/accounts/AccountsList.vue'

vi.mock('../services/accountService', () => ({
  accountService: {
    getList: () =>
      Promise.resolve([
        { id: 1, name: 'Conto UniCredit', kind: 'bank', created_at: '', updated_at: '', url: '' },
        { id: 2, name: 'Carta Revolut', kind: 'card', created_at: '', updated_at: '', url: '' },
      ]),
    destroy: vi.fn(),
  },
}))

describe('AccountsList', () => {
  it('lists all accounts with their kind label', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(2)
    expect(wrapper.text()).toContain('Conto UniCredit')
    expect(wrapper.text()).toContain('Banca')
    expect(wrapper.text()).toContain('Carta Revolut')
    expect(wrapper.text()).toContain('Carta')
  })
})
