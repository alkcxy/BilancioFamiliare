import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import TypesList from '../views/types/TypesList.vue'

const TYPES = [
  { id: 1, name: 'Attiva', disabled: false, description: null, master_type_id: 1, master_type: null, created_at: '', updated_at: '', url: '' },
  { id: 2, name: 'Spenta', disabled: true, description: null, master_type_id: 2, master_type: null, created_at: '', updated_at: '', url: '' },
]

const mocks = vi.hoisted(() => ({ getPage: vi.fn(), destroy: vi.fn() }))

vi.mock('../services/typeService', () => ({
  typeService: {
    getPage: mocks.getPage,
    destroy: mocks.destroy,
  },
}))

describe('TypesList', () => {
  beforeEach(() => {
    mocks.getPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: TYPES, page, per_page: 30, total: TYPES.length }),
    )
  })

  it('paginates with the bar above and below the table', async () => {
    mocks.getPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: [{ ...TYPES[0], id: page }], page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(TypesList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    expect(wrapper.findAll('.pagination-bar').length).toBe(2)
    expect(mocks.getPage).toHaveBeenCalledWith(1, undefined)
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(2, undefined)
  })

  it('lists all types, inactive ones with a badge', async () => {
    const wrapper = mount(TypesList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(2)
    expect(wrapper.text()).toContain('Attiva')
    expect(wrapper.text()).toContain('Spenta')
    expect(wrapper.text()).toContain('disabilitata')
  })

  it('searches live after 3 characters and restores the full list when cleared', async () => {
    vi.useFakeTimers()
    const wrapper = mount(TypesList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    const input = wrapper.find('input[type="search"]')
    await input.setValue('Att')
    vi.advanceTimersByTime(300)
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, 'Att')
    await input.setValue('At')
    vi.advanceTimersByTime(300)
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, undefined)
    await input.setValue('')
    vi.advanceTimersByTime(300)
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, undefined)
    vi.useRealTimers()
  })
})
