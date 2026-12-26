import { describe, it, expect, beforeEach } from 'vitest'
import { setActivePinia, createPinia } from 'pinia'
import { useListSearchStore } from '../stores/listSearch'

describe('listSearchStore', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
  })

  it('returns an empty string when nothing was saved', () => {
    const store = useListSearchStore()
    expect(store.get('operations')).toBe('')
    expect(store.get('types')).toBe('')
    expect(store.get('transfers')).toBe('')
  })

  it('saves and restores the query independently per list', () => {
    const store = useListSearchStore()
    store.set('operations', 'caff')
    store.set('types', 'ali')
    expect(store.get('operations')).toBe('caff')
    expect(store.get('types')).toBe('ali')
    expect(store.get('transfers')).toBe('')
  })

  it('restores the query in a fresh store instance (sessionStorage)', () => {
    const first = useListSearchStore()
    first.set('operations', 'caff')
    setActivePinia(createPinia())
    const second = useListSearchStore()
    expect(second.get('operations')).toBe('caff')
  })

  it('treats corrupt sessionStorage content as empty', () => {
    sessionStorage.setItem('bilancio:list-search', 'not-json{')
    setActivePinia(createPinia())
    const store = useListSearchStore()
    expect(store.get('operations')).toBe('')
  })
})
