import { watch, computed, onUnmounted, type Ref } from 'vue'
import { useListSearchStore, type ListSearchKey } from '../stores/listSearch'

export const LIVE_SEARCH_MIN_CHARS = 3
export const LIVE_SEARCH_DEBOUNCE_MS = 300

interface LiveSearchOptions {
  debounceMs?: number
  persist?: ListSearchKey
}

// Debounced watcher on a search input: onSearch runs debounceMs after the
// last keystroke, and a pending search is cancelled on unmount.
// activeQuery is the value to send as q: the key itself when it reaches
// LIVE_SEARCH_MIN_CHARS, undefined otherwise (so shorter input lists
// everything). With persist, the input starts from the last saved query of
// that list and every keystroke is saved, so returning to the page restores
// the filter.
export function useLiveSearch(key: Ref<string>, onSearch: () => void, options: LiveSearchOptions = {}) {
  const { debounceMs = LIVE_SEARCH_DEBOUNCE_MS, persist } = options
  const store = persist ? useListSearchStore() : null
  if (store && persist) key.value = store.get(persist)

  const activeQuery = computed(() => (key.value.length >= LIVE_SEARCH_MIN_CHARS ? key.value : undefined))

  let timer: ReturnType<typeof setTimeout> | null = null

  watch(key, (value) => {
    if (store && persist) store.set(persist, value)
    if (timer !== null) clearTimeout(timer)
    timer = setTimeout(() => {
      timer = null
      onSearch()
    }, debounceMs)
  })

  onUnmounted(() => {
    if (timer !== null) clearTimeout(timer)
  })

  return { activeQuery }
}
