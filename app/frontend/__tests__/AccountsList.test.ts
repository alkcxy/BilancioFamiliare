import { describe, it, expect, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountsList from '../views/accounts/AccountsList.vue'

vi.mock('../services/accountService', () => ({
  accountService: {
    getList: () =>
      Promise.resolve([
        { id: 1, name: 'Conto UniCredit', iban: 'IT60X0542811101000000123456', cash: false, created_at: '', updated_at: '', url: '' },
        { id: 2, name: 'Contanti', iban: null, cash: true, created_at: '', updated_at: '', url: '' },
      ]),
    destroy: vi.fn(),
  },
}))

describe('AccountsList', () => {
  it('lists all accounts with their IBAN', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(2)
    expect(wrapper.text()).toContain('Conto UniCredit')
    expect(wrapper.text()).toContain('IT60X0542811101000000123456')
    expect(wrapper.text()).toContain('Contanti')
    expect(wrapper.text()).toContain('IBAN')
  })

  it('shows a Contanti badge only on cash accounts', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    const cashRow = rows.find((r) => r.text().includes('Contanti'))!
    const bankRow = rows.find((r) => r.text().includes('Conto UniCredit'))!
    expect(cashRow.find('.badge').text()).toContain('Contanti')
    expect(bankRow.find('.badge').exists()).toBe(false)
  })
})
