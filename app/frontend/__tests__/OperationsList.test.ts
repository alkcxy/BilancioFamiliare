import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import OperationsList from '../views/operations/OperationsList.vue'
import { useOperationsStore } from '../stores/operations'
import { LIVE_SEARCH_DEBOUNCE_MS } from '../composables/useLiveSearch'

const mocks = vi.hoisted(() => ({
  getList: vi.fn(),
  destroy: vi.fn().mockResolvedValue(undefined),
}))

vi.mock('../services/operationService', () => ({
  operationService: { getList: mocks.getList, destroy: mocks.destroy },
}))

const GLOBAL_STUBS = { stubs: { RouterLink: { template: '<a><slot /></a>' } } }

function ops(n: number) {
  return Array.from({ length: n }, (_, i) => ({
    id: i + 1,
    date: '2026-01-01',
    type: { name: 't' },
    user: { name: 'u' },
    amount: 1,
    sign: '-',
  }))
}

describe('OperationsList pagination', () => {
  afterEach(() => {
    vi.useRealTimers()
  })

  beforeEach(() => {
    setActivePinia(createPinia())
    sessionStorage.clear()
    vi.clearAllMocks()
    mocks.getList.mockResolvedValue({ items: [], page: 1, per_page: 30, total: 0 })
  })

  it('loads page 1 on mount and shows the total count', async () => {
    mocks.getList.mockResolvedValue({ items: ops(30), page: 1, per_page: 30, total: 55 })
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(mocks.getList).toHaveBeenCalledWith(undefined, 1)
    expect(wrapper.text()).toContain('55')
    expect(wrapper.findAll('tbody tr').length).toBe(30)
  })

  it('shows the pagination bar above and below the table', async () => {
    mocks.getList.mockResolvedValue({ items: ops(30), page: 1, per_page: 30, total: 55 })
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(wrapper.findAll('.pagination-bar').length).toBe(2)
    expect(wrapper.findAll('[data-testid="page-next"]').length).toBe(2)
    expect(wrapper.findAll('[data-testid="page-prev"]').length).toBe(2)
  })

  it('loads the next page when clicking Avanti', async () => {
    mocks.getList.mockImplementation((key: string | undefined, page: number) =>
      Promise.resolve({ items: ops(25), page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith(undefined, 2)
    expect(wrapper.text()).toContain('Pagina 2 di 2')
  })

  it('searches live after 3 characters, with no search button', async () => {
    vi.useFakeTimers()
    mocks.getList.mockImplementation((key: string | undefined, page: number) =>
      Promise.resolve({ items: ops(1), page, per_page: 30, total: 31 }),
    )
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(wrapper.find('button.btn-info').exists()).toBe(false)
    await wrapper.find('input[type="search"]').setValue('caffe')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith('caffe', 1)
    vi.useRealTimers()
  })

  it('does not filter below 3 characters and restores the full list when cleared', async () => {
    vi.useFakeTimers()
    mocks.getList.mockImplementation((key: string | undefined, page: number) =>
      Promise.resolve({ items: ops(1), page, per_page: 30, total: 31 }),
    )
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    const input = wrapper.find('input[type="search"]')
    await input.setValue('ca')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith(undefined, 1)
    await input.setValue('caffe')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith('caffe', 1)
    await input.setValue('')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith(undefined, 1)
    vi.useRealTimers()
  })

  it('restores the last search when the page is mounted again', async () => {
    vi.useFakeTimers()
    mocks.getList.mockImplementation((key: string | undefined, page: number) =>
      Promise.resolve({ items: ops(1), page, per_page: 30, total: 31 }),
    )
    const first = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    await first.find('input[type="search"]').setValue('caffe')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    first.unmount()
    mocks.getList.mockClear()
    const second = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    expect((second.find('input[type="search"]').element as HTMLInputElement).value).toBe('caffe')
    expect(mocks.getList).toHaveBeenLastCalledWith('caffe', 1)
    vi.useRealTimers()
  })

  it('resets to page 1 when a new search starts from another page', async () => {
    vi.useFakeTimers()
    mocks.getList.mockImplementation((key: string | undefined, page: number) =>
      Promise.resolve({ items: ops(25), page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith(undefined, 2)
    await wrapper.find('input[type="search"]').setValue('caffe')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith('caffe', 1)
    vi.useRealTimers()
  })

  it('keeps the filter when changing page during a search', async () => {
    vi.useFakeTimers()
    mocks.getList.mockImplementation((key: string | undefined, page: number) =>
      Promise.resolve({ items: ops(25), page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    await wrapper.find('input[type="search"]').setValue('caffe')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith('caffe', 1)
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getList).toHaveBeenLastCalledWith('caffe', 2)
    vi.useRealTimers()
  })

  it('reloads the current page when the operations store version changes', async () => {
    mocks.getList.mockResolvedValue({ items: ops(30), page: 1, per_page: 30, total: 55 })
    mount(OperationsList, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(mocks.getList).toHaveBeenCalledTimes(1)
    useOperationsStore().version++
    await flushPromises()
    expect(mocks.getList).toHaveBeenCalledTimes(2)
    expect(mocks.getList).toHaveBeenLastCalledWith(undefined, 1)
  })
})
