import { describe, it, expect, vi, beforeEach } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'

vi.mock('../../lib/api', () => ({
  api: {
    get: vi.fn((url: string) => {
      if (url.startsWith('/operations/max.json')) return Promise.resolve([{ year: 2026, max: 5 }])
      if (url.startsWith('/operations/year/')) return Promise.resolve([])
      return Promise.resolve([])
    }),
  },
}))

import { api } from '../../lib/api'
import { operationService } from '../operationService'
import { useOperationsStore } from '../../stores/operations'

describe('operationService.year', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
  })

  it('refetches /operations/max.json on every year() call so the staleness check stays current', async () => {
    await operationService.year(2026)
    await operationService.year(2026)
    await operationService.year(2025)
    const maxCalls = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/max.json'))
    expect(maxCalls.length).toBe(3)
  })

  it('dedupes concurrent getMax calls into one request', async () => {
    const [a, b] = await Promise.all([operationService.getMax(), operationService.getMax()])
    expect(a).toEqual(b)
    const maxCalls = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/max.json'))
    expect(maxCalls.length).toBe(1)
  })

  it('refetches getMax even when the store is already populated', async () => {
    await operationService.getMax()
    vi.mocked(api.get).mockClear()
    const fresh = await operationService.getMax()
    expect(fresh).toEqual([{ year: 2026, max: 5 }])
    expect(vi.mocked(api.get).mock.calls.length).toBe(1)
  })

  it('dedupes concurrent year() calls into one request per year', async () => {
    await Promise.all([operationService.year(2026), operationService.year(2026), operationService.year(2026)])
    const yearCalls = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/year/2026'))
    expect(yearCalls.length).toBe(1)
    // once landed, the store is fresh: no further request
    await operationService.year(2026)
    const yearCallsAfter = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/year/2026'))
    expect(yearCallsAfter.length).toBe(1)
  })
})

describe('operationService.getList', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
  })

  it('requests /operations.json with page and per_page and returns the page object', async () => {
    const page = { operations: [{ id: 1 }], page: 2, per_page: 30, total: 55 }
    vi.mocked(api.get).mockImplementation((url: string) => {
      if (String(url).startsWith('/operations.json')) return Promise.resolve(page)
      if (String(url).startsWith('/operations/max.json')) return Promise.resolve([{ year: 2026, max: 5 }])
      return Promise.resolve([])
    })
    const res = await operationService.getList('test', 2)
    expect(res).toEqual({ items: [{ id: 1 }], page: 2, per_page: 30, total: 55 })
    const call = vi.mocked(api.get).mock.calls.find(([url]) => String(url).startsWith('/operations.json'))
    expect(String(call?.[0])).toContain('page=2')
    expect(String(call?.[0])).toContain('per_page=30')
    expect(String(call?.[0])).toContain('q=test')
  })

  it('does not populate the byYear store (that is year() via /operations/year/:year)', async () => {
    vi.mocked(api.get).mockImplementation((url: string) => {
      if (String(url).startsWith('/operations.json'))
        return Promise.resolve({ operations: [{ id: 1, year: 2026 }], page: 1, per_page: 30, total: 1 })
      return Promise.resolve([])
    })
    await operationService.getList()
    expect(useOperationsStore().getYear(2026)).toBeUndefined()
  })
})

describe('operationService.chartData', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
  })

  it('appends type_ids to the query string when provided', async () => {
    await operationService.chartData([2026], [3, 1])
    const call = vi.mocked(api.get).mock.calls.find(([url]) => String(url).startsWith('/operations/chart_data.json'))
    expect(String(call?.[0])).toContain('years=2026')
    expect(String(call?.[0])).toContain('type_ids=3,1')
  })

  it('omits type_ids when the array is empty or not provided', async () => {
    await operationService.chartData([2025, 2026])
    await operationService.chartData([2026], [])
    const calls = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/chart_data.json'))
    expect(calls.length).toBe(2)
    expect(String(calls[0]?.[0])).toContain('years=2025,2026')
    expect(String(calls[1]?.[0])).toContain('years=2026')
    for (const [url] of calls) expect(String(url)).not.toContain('type_ids')
  })
})
