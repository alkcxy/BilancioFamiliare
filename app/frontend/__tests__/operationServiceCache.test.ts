import { describe, it, expect, vi, beforeEach } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { operationService } from '../services/operationService'
import { op } from './fixtures/operation'

const getMock = vi.hoisted(() => vi.fn())

vi.mock('../lib/api', () => ({
  api: { get: (...args: unknown[]) => getMock(...args) },
}))

describe('operationService year cache freshness', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    getMock.mockReset()
  })

  it('refetches year data when the server max changed since the last load', async () => {
    const yearDataV1 = [op({ id: 1, year: 2026 })]
    const yearDataV2 = [op({ id: 1, year: 2026 }), op({ id: 2, year: 2026 })]
    let max = 1000
    getMock.mockImplementation((url: string) => {
      if (url === '/operations/max.json') return Promise.resolve([{ year: 2026, max }])
      if (url === '/operations/year/2026.json') {
        return Promise.resolve(max === 1000 ? yearDataV1 : yearDataV2)
      }
      return Promise.reject(new Error(`unexpected url ${url}`))
    })

    const first = await operationService.year(2026)
    expect(first).toHaveLength(1)

    max = 2000 // the server changed (e.g. a movement was updated)
    const second = await operationService.year(2026)
    expect(second).toHaveLength(2)
  })
})
