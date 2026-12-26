import { describe, it, expect, vi, afterEach, beforeEach } from 'vitest'
import { defineComponent, ref } from 'vue'
import { mount } from '@vue/test-utils'
import { setActivePinia, createPinia } from 'pinia'
import { useLiveSearch, LIVE_SEARCH_DEBOUNCE_MS } from '../composables/useLiveSearch'
import { useListSearchStore } from '../stores/listSearch'

function makeWrapper(onSearch: () => void, persist?: 'operations' | 'types' | 'transfers') {
  return defineComponent({
    setup() {
      const key = ref('')
      useLiveSearch(key, onSearch, persist ? { persist } : {})
      return { key }
    },
    template: '<input v-model="key" type="search" />',
  })
}

describe('useLiveSearch', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  it('invokes onSearch only after the debounce delay', async () => {
    vi.useFakeTimers()
    const onSearch = vi.fn()
    const wrapper = mount(makeWrapper(onSearch))
    await wrapper.find('input').setValue('abc')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS - 1)
    expect(onSearch).not.toHaveBeenCalled()
    vi.advanceTimersByTime(1)
    expect(onSearch).toHaveBeenCalledTimes(1)
  })

  it('resets the debounce timer on every keystroke', async () => {
    vi.useFakeTimers()
    const onSearch = vi.fn()
    const wrapper = mount(makeWrapper(onSearch))
    const input = wrapper.find('input')
    await input.setValue('a')
    vi.advanceTimersByTime(100)
    await input.setValue('ab')
    vi.advanceTimersByTime(100)
    await input.setValue('abc')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS - 1)
    expect(onSearch).not.toHaveBeenCalled()
    vi.advanceTimersByTime(1)
    expect(onSearch).toHaveBeenCalledTimes(1)
  })

  it('cancels the pending search on unmount', async () => {
    vi.useFakeTimers()
    const onSearch = vi.fn()
    const wrapper = mount(makeWrapper(onSearch))
    await wrapper.find('input').setValue('abc')
    wrapper.unmount()
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS * 2)
    expect(onSearch).not.toHaveBeenCalled()
  })

  it('with persist, restores the saved query on setup and saves every keystroke', async () => {
    vi.useFakeTimers()
    const store = useListSearchStore()
    store.set('operations', 'caff')
    const onSearch = vi.fn()
    const wrapper = mount(makeWrapper(onSearch, 'operations'))
    expect((wrapper.find('input').element as HTMLInputElement).value).toBe('caff')
    await wrapper.find('input').setValue('caffè')
    expect(store.get('operations')).toBe('caffè')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    expect(onSearch).toHaveBeenCalledTimes(1)
  })

  it('with persist, keeps the lists independent', async () => {
    vi.useFakeTimers()
    const store = useListSearchStore()
    store.set('types', 'ali')
    const wrapper = mount(makeWrapper(vi.fn(), 'operations'))
    expect((wrapper.find('input').element as HTMLInputElement).value).toBe('')
    await wrapper.find('input').setValue('xyz')
    expect(store.get('operations')).toBe('xyz')
    expect(store.get('types')).toBe('ali')
  })
})
