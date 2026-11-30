import { describe, it, expect, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import TypesList from '../views/types/TypesList.vue'

vi.mock('../services/typeService', () => ({
  typeService: {
    getList: () =>
      Promise.resolve([
        { id: 1, name: 'Attiva', active: true, description: null, master_type_id: 1, master_type: null, created_at: '', updated_at: '', url: '' },
        { id: 2, name: 'Spenta', active: false, description: null, master_type_id: 2, master_type: null, created_at: '', updated_at: '', url: '' },
      ]),
    destroy: vi.fn(),
  },
}))

describe('TypesList', () => {
  it('shows only active types by default', async () => {
    const wrapper = mount(TypesList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(1)
    expect(wrapper.text()).toContain('Attiva')
    expect(wrapper.text()).not.toContain('Spenta')
  })
})
