import { defineStore } from 'pinia'
import { ref } from 'vue'

export type ListSearchKey = 'operations' | 'types' | 'transfers'

const STORAGE_KEY = 'bilancio:list-search'

function readQueries(): Record<string, string> {
  try {
    const parsed: unknown = JSON.parse(sessionStorage.getItem(STORAGE_KEY) ?? '{}')
    return parsed && typeof parsed === 'object' ? (parsed as Record<string, string>) : {}
  } catch {
    return {}
  }
}

// Last search string of each list page, kept in sessionStorage so that
// coming back to a list (or reloading the page) restores the filtered view.
// The entries are cleared when the tab closes.
export const useListSearchStore = defineStore('listSearch', () => {
  const queries = ref<Record<string, string>>(readQueries())

  function get(list: ListSearchKey): string {
    return queries.value[list] ?? ''
  }

  function set(list: ListSearchKey, value: string) {
    queries.value[list] = value
    sessionStorage.setItem(STORAGE_KEY, JSON.stringify(queries.value))
  }

  return { get, set }
})
