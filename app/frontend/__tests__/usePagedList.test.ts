import { describe, it, expect, vi } from 'vitest'
import { usePagedList } from '../composables/usePagedList'
import { PER_PAGE } from '../lib/cachedList'
import type { ListPage } from '../types'

function page<T>(items: T[], page: number, total: number, per_page = PER_PAGE): ListPage<T> {
  return { items, page, per_page, total }
}

describe('usePagedList', () => {
  it('load() popola items, total e page dal loader e calcola totalPages', async () => {
    const loader = vi.fn().mockResolvedValue(page([{ id: 1 }], 1, 45))
    const list = usePagedList(loader)
    await list.load()
    expect(list.items.value).toEqual([{ id: 1 }])
    expect(list.total.value).toBe(45)
    expect(list.page.value).toBe(1)
    expect(list.perPage.value).toBe(PER_PAGE)
    expect(list.totalPages.value).toBe(2)
  })

  it('goTo() carica la pagina richiesta', async () => {
    const loader = vi.fn((p: number) => Promise.resolve(page([{ id: p }], p, 90)))
    const list = usePagedList(loader)
    await list.load()
    await list.goTo(2)
    expect(loader).toHaveBeenLastCalledWith(2)
    expect(list.page.value).toBe(2)
    expect(list.items.value).toEqual([{ id: 2 }])
  })

  it('goTo() fuori range o sulla pagina corrente non ricarica', async () => {
    const loader = vi.fn().mockResolvedValue(page([], 1, 10))
    const list = usePagedList(loader)
    await list.load()
    loader.mockClear()
    await list.goTo(0)
    await list.goTo(2)
    await list.goTo(1)
    expect(loader).not.toHaveBeenCalled()
  })

  it('totalPages è almeno 1 anche con zero risultati', async () => {
    const loader = vi.fn().mockResolvedValue(page([], 1, 0))
    const list = usePagedList(loader)
    await list.load()
    expect(list.totalPages.value).toBe(1)
  })

  it('ignores a stale response that resolves after a newer load', async () => {
    let resolveFirst!: (value: ListPage<{ id: number }>) => void
    let resolveSecond!: (value: ListPage<{ id: number }>) => void
    const loader = vi
      .fn()
      .mockImplementationOnce(() => new Promise<ListPage<{ id: number }>>((res) => { resolveFirst = res }))
      .mockImplementationOnce(() => new Promise<ListPage<{ id: number }>>((res) => { resolveSecond = res }))
    const list = usePagedList(loader)
    const first = list.load()
    const second = list.load()
    resolveSecond(page([{ id: 2 }], 1, 2))
    await second
    resolveFirst(page([{ id: 1 }], 1, 1))
    await first
    expect(list.items.value).toEqual([{ id: 2 }])
    expect(list.total.value).toBe(2)
  })
})
