import { describe, it, expect, vi, afterEach } from 'vitest'
import { defineComponent, ref } from 'vue'
import { mount } from '@vue/test-utils'
import { useLiveSearch, LIVE_SEARCH_DEBOUNCE_MS } from '../composables/useLiveSearch'

function makeWrapper(onSearch: () => void) {
  return defineComponent({
    setup() {
      const key = ref('')
      useLiveSearch(key, onSearch)
      return { key }
    },
    template: '<input v-model="key" type="search" />',
  })
}

describe('useLiveSearch', () => {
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
})
