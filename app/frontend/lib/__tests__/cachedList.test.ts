import { describe, it, expect, vi, beforeEach } from 'vitest'

vi.mock('../api', () => ({
  api: { get: vi.fn(() => Promise.resolve([{ id: 1 }])) },
}))

import { api } from '../api'
import { makeCachedList } from '../cachedList'

describe('makeCachedList', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('caches the list within the TTL and invalidates on demand', async () => {
    const list = makeCachedList<{ id: number }>('/things.json')
    await list.getList()
    await list.getList()
    expect(vi.mocked(api.get).mock.calls.length).toBe(1)
    list.invalidate()
    await list.getList()
    expect(vi.mocked(api.get).mock.calls.length).toBe(2)
  })

  it('dedupes concurrent getList calls into one request', async () => {
    const list = makeCachedList<{ id: number }>('/things.json')
    await Promise.all([list.getList(), list.getList(), list.getList()])
    expect(vi.mocked(api.get).mock.calls.length).toBe(1)
  })
})
