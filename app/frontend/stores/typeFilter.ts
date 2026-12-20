import { defineStore } from 'pinia'
import { ref, watch } from 'vue'

const STORAGE_KEY = 'bilancio:typeFilter:selectedTypeIds'

function loadSaved(): number[] {
  try {
    const raw = sessionStorage.getItem(STORAGE_KEY)
    const parsed: unknown = raw ? JSON.parse(raw) : []
    return Array.isArray(parsed) ? parsed.filter((n): n is number => Number.isInteger(n)) : []
  } catch {
    return []
  }
}

// Selected category filter, shared by Home/Year/Month views and persisted
// in sessionStorage so it survives page navigation (and reload)
export const useTypeFilterStore = defineStore('typeFilter', () => {
  const selectedTypeIds = ref<number[]>(loadSaved())

  watch(selectedTypeIds, (ids) => {
    try {
      sessionStorage.setItem(STORAGE_KEY, JSON.stringify(ids))
    } catch {
      // storage unavailable: keep the in-memory value only
    }
  }, { deep: true, flush: 'sync' })

  function set(ids: number[]) {
    selectedTypeIds.value = [...ids]
  }

  function toggle(id: number) {
    selectedTypeIds.value = selectedTypeIds.value.includes(id)
      ? selectedTypeIds.value.filter((i) => i !== id)
      : [...selectedTypeIds.value, id]
  }

  return { selectedTypeIds, set, toggle }
})
