import { describe, it, expect, vi, beforeEach } from 'vitest'

const defaultGet = vi.hoisted(() => (url: string) => {
  if (String(url).includes('page=1'))
    return Promise.resolve({ page: 1, per_page: 30, total: 2, things: [{ id: 1 }, { id: 2 }] })
  return Promise.resolve({ page: 2, per_page: 30, total: 2, things: [] })
})

vi.mock('../api', () => ({
  api: { get: vi.fn(defaultGet) },
}))

import { api } from '../api'
import { makePagedList } from '../cachedList'

describe('makePagedList', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.mocked(api.get).mockImplementation(defaultGet)
  })

  it('getList fetches the full list and caches it within the TTL, invalidate forces a refetch', async () => {
    const list = makePagedList<{ id: number }, 'things'>('/things.json', 'things')
    const a = await list.getList()
    expect(a).toEqual([{ id: 1 }, { id: 2 }])
    await list.getList()
    expect(vi.mocked(api.get).mock.calls.filter(([u]) => String(u).includes('page=1')).length).toBe(1)
    list.invalidate()
    await list.getList()
    expect(vi.mocked(api.get).mock.calls.filter(([u]) => String(u).includes('page=1')).length).toBe(2)
  })

  it('getList follows pagination when the total spans multiple pages', async () => {
    vi.mocked(api.get).mockImplementation((url: string) => {
      if (String(url).includes('page=1'))
        return Promise.resolve({ page: 1, per_page: 30, total: 35, things: Array.from({ length: 30 }, (_, i) => ({ id: i + 1 })) })
      return Promise.resolve({ page: 2, per_page: 30, total: 35, things: [{ id: 31 }, { id: 32 }, { id: 33 }, { id: 34 }, { id: 35 }] })
    })
    const list = makePagedList<{ id: number }, 'things'>('/things.json', 'things')
    const a = await list.getList()
    expect(a.length).toBe(35)
  })

  it('dedupes concurrent getList calls into one request', async () => {
    const list = makePagedList<{ id: number }, 'things'>('/things.json', 'things')
    await Promise.all([list.getList(), list.getList(), list.getList()])
    expect(vi.mocked(api.get).mock.calls.filter(([u]) => String(u).includes('page=1')).length).toBe(1)
  })

  it('getPage fetches a single page without touching the full-list cache', async () => {
    const list = makePagedList<{ id: number }, 'things'>('/things.json', 'things')
    const p = await list.getPage(2)
    expect(p).toEqual({ items: [], page: 2, per_page: 30, total: 2 })
    expect(String(vi.mocked(api.get).mock.calls[0][0])).toContain('page=2')
  })
})
