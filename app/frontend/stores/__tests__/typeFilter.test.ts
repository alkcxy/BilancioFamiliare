import { describe, it, expect, beforeEach } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { useTypeFilterStore } from '../typeFilter'

const KEY = 'bilancio:typeFilter:selectedTypeIds'

describe('typeFilter store', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
  })

  it('toggles ids and persists them to sessionStorage', () => {
    const store = useTypeFilterStore()
    store.toggle(1)
    store.toggle(2)
    expect(store.selectedTypeIds).toEqual([1, 2])
    expect(JSON.parse(sessionStorage.getItem(KEY)!)).toEqual([1, 2])
    store.toggle(1)
    expect(store.selectedTypeIds).toEqual([2])
    expect(JSON.parse(sessionStorage.getItem(KEY)!)).toEqual([2])
  })

  it('restores the selection from sessionStorage (survives page change/reload)', () => {
    sessionStorage.setItem(KEY, JSON.stringify([7, 9]))
    setActivePinia(createPinia())
    const store = useTypeFilterStore()
    expect(store.selectedTypeIds).toEqual([7, 9])
  })

  it('ignores corrupted storage and non-integer values', () => {
    sessionStorage.setItem(KEY, 'not json')
    setActivePinia(createPinia())
    expect(useTypeFilterStore().selectedTypeIds).toEqual([])
    sessionStorage.setItem(KEY, JSON.stringify([3, 'x', 1.5, null]))
    setActivePinia(createPinia())
    expect(useTypeFilterStore().selectedTypeIds).toEqual([3])
  })
})
