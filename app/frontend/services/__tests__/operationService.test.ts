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
})
