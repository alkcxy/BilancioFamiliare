import { describe, it, expect, beforeEach } from 'vitest'
import { watch, nextTick } from 'vue'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../operations'
import { op } from '../../__tests__/fixtures/operation'
import type { CablePayload } from '../../types'

describe('useOperationsStore.setYear', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
  })

  it('drops operations that do not belong to the given year, protecting every reader of byYear', () => {
    const store = useOperationsStore()

    store.setYear(2026, [
      op({ id: 1, year: 2026 }),
      op({ id: 2, year: 2024 }),
    ])

    expect(store.getYear(2026)).toEqual([op({ id: 1, year: 2026 })])
  })
})

describe('useOperationsStore.applyUpdate', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
  })

  it('moves an operation out of its old year when the update broadcasts only the new one', () => {
    const store = useOperationsStore()
    store.setYear(2026, [op({ id: 1, year: 2026, month: 3, date: '2026-03-05' })])
    store.setYear(2025, [])

    const moved = op({ id: 1, year: 2025, month: 11, date: '2025-11-02' })
    store.applyUpdate({ method: 'update', message: moved, year: 2025, max: 0 })

    expect(store.getYear(2026)).toEqual([])
    expect(store.getYear(2025)).toEqual([moved])
  })

  it('updates in place without reordering when the year does not change', () => {
    const store = useOperationsStore()
    store.setYear(2026, [
      op({ id: 1, year: 2026, month: 1, date: '2026-01-10' }),
      op({ id: 2, year: 2026, month: 2, date: '2026-02-10' }),
    ])

    const edited = op({ id: 1, year: 2026, month: 1, date: '2026-01-10', amount: 99 })
    store.applyUpdate({ method: 'update', message: edited, year: 2026, max: 0 })

    expect(store.getYear(2026)).toEqual([edited, op({ id: 2, year: 2026, month: 2, date: '2026-02-10' })])
  })

  it('survives a payload without a message (bulk_create) instead of throwing in the cable handler', () => {
    const store = useOperationsStore()
    store.setYear(2026, [op({ id: 1, year: 2026 })])

    expect(() =>
      store.applyUpdate({ method: 'bulk_create', year: 2026, max: 99 } as unknown as CablePayload),
    ).not.toThrow()
    expect(store.getYear(2026)).toEqual([op({ id: 1, year: 2026 })])
  })
})

describe('useOperationsStore.setMax', () => {
  it('does not replace maxByYear when the entries are unchanged, so watchers do not refire', async () => {
    const store = useOperationsStore()
    let fires = 0
    watch(() => store.maxByYear, () => { fires++ })

    store.setMax([{ year: 2026, max: 10 }])
    await nextTick()
    expect(fires).toBe(1)

    store.setMax([{ year: 2026, max: 10 }])
    await nextTick()
    expect(fires).toBe(1)

    store.setMax([{ year: 2026, max: 11 }])
    await nextTick()
    expect(fires).toBe(2)
  })
})

describe('useOperationsStore.version', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
  })

  it('bumps on every cable update, even when max does not change (update keeps the same max)', async () => {
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 10 }])
    store.setYear(2026, [op({ id: 1, year: 2026, amount: 10 })])
    const v = store.version

    const edited = op({ id: 1, year: 2026, amount: 99 })
    store.applyUpdate({ method: 'update', message: edited, year: 2026, max: 10 })
    await nextTick()
    expect(store.version).toBe(v + 1)
    // store data is updated too, so year() serves fresh data without a refetch
    expect(store.getYear(2026)).toEqual([edited])
    expect(store.isFresh(2026)).toBe(true)
  })

  it('does not bump when setMax receives unchanged entries', () => {
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 10 }])
    const v = store.version
    store.setMax([{ year: 2026, max: 10 }])
    expect(store.version).toBe(v)
  })

  it('does not bump on the initial population (empty -> filled), bumps on later real changes', () => {
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 10 }])
    expect(store.version).toBe(0)
    store.setMax([{ year: 2026, max: 11 }])
    expect(store.version).toBe(1)
  })

  it('adds a new year entry to maxByYear on a cable create in an unseen year', () => {
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 10 }])
    const created = op({ id: 20, year: 2027 })
    store.applyUpdate({ method: 'create', message: created, year: 2027, max: 99 })
    expect(store.maxOf(2027)).toBe(99)
    expect(store.version).toBeGreaterThan(0)
  })

  it('invalidates freshness on a message-less event (bulk_create) even when max is unchanged', () => {
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 10 }])
    store.setYear(2026, [op({ id: 1, year: 2026 })])
    expect(store.isFresh(2026)).toBe(true)
    store.applyUpdate({ method: 'bulk_create', year: 2026, max: 10 } as unknown as CablePayload)
    expect(store.isFresh(2026)).toBe(false)
  })

  it('removes an operation from its old year when an update moves it to another year', () => {
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 10 }, { year: 2027, max: 5 }])
    store.setYear(2026, [op({ id: 1, year: 2026 })])
    store.setYear(2027, [])
    const moved = op({ id: 1, year: 2027 })
    store.applyUpdate({ method: 'update', message: moved, year: 2027, max: 10 })
    expect(store.getYear(2026)).toEqual([])
    expect(store.getYear(2027)).toEqual([moved])
  })
})
