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

  it('fetches /operations/max.json only once while maxByYear is populated', async () => {
    await operationService.year(2026)
    await operationService.year(2026)
    await operationService.year(2025)
    const maxCalls = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/max.json'))
    expect(maxCalls.length).toBe(1)
  })

  it('dedupes concurrent getMax calls into one request', async () => {
    const [a, b] = await Promise.all([operationService.getMax(), operationService.getMax()])
    expect(a).toEqual(b)
    const maxCalls = vi.mocked(api.get).mock.calls.filter(([url]) => String(url).startsWith('/operations/max.json'))
    expect(maxCalls.length).toBe(1)
  })

  it('serves getMax from the store cache without a request once populated', async () => {
    await operationService.getMax()
    vi.mocked(api.get).mockClear()
    const cached = await operationService.getMax()
    expect(cached).toEqual([{ year: 2026, max: 5 }])
    expect(vi.mocked(api.get).mock.calls.length).toBe(0)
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
