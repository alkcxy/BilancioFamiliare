import { watch, onUnmounted, type Ref } from 'vue'

export const LIVE_SEARCH_MIN_CHARS = 3
export const LIVE_SEARCH_DEBOUNCE_MS = 300

// Debounced watcher on a search input: onSearch runs debounceMs after the
// last keystroke, and a pending search is cancelled on unmount. The caller
// maps key to the request (e.g. send q only when key.length >=
// LIVE_SEARCH_MIN_CHARS, so shorter input lists everything).
export function useLiveSearch(key: Ref<string>, onSearch: () => void, debounceMs = LIVE_SEARCH_DEBOUNCE_MS) {
  let timer: ReturnType<typeof setTimeout> | null = null

  watch(key, () => {
    if (timer !== null) clearTimeout(timer)
    timer = setTimeout(() => {
      timer = null
      onSearch()
    }, debounceMs)
  })

  onUnmounted(() => {
    if (timer !== null) clearTimeout(timer)
  })
}
