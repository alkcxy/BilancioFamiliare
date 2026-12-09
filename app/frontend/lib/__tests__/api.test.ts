import { describe, it, expect, vi, beforeEach } from 'vitest'

vi.mock('../../stores/auth', () => ({
  useAuthStore: () => ({ token: 'tok', clearToken: vi.fn() }),
}))

vi.mock('../../router', () => ({
  router: { push: vi.fn() },
}))

import { api } from '../api'

function mockResponse(status: number, body: unknown, jsonThrows = false) {
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: { get: () => null },
    json: () => (jsonThrows ? Promise.reject(new Error('not json')) : Promise.resolve(body)),
  } as unknown as Response
}

describe('api error handling', () => {
  beforeEach(() => {
    vi.restoreAllMocks()
  })

  it('returns parsed JSON on success', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(mockResponse(200, { hello: 'world' })))
    await expect(api.get<{ hello: string }>('/x.json')).resolves.toEqual({ hello: 'world' })
  })

  it('flattens ActiveRecord errors hash on 422', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(mockResponse(422, {
      withdrawal_ids: ["i prelievi selezionati non coprono l'importo"],
      amount: ['is invalid'],
    })))
    await expect(api.post('/operations.json', {})).rejects.toThrow("i prelievi selezionati non coprono l'importo")
    await expect(api.post('/operations.json', {})).rejects.toThrow('is invalid')
  })

  it('joins body.errors array on 422', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(mockResponse(422, { errors: ['first problem', 'second problem'] })))
    const err = await api.post('/operations.json', {}).catch((e: Error) => e)
    expect(err).toBeInstanceOf(Error)
    expect((err as Error).message).toContain('first problem')
    expect((err as Error).message).toContain('second problem')
  })

  it('uses body.error string when present', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(mockResponse(422, { error: 'boom happened' })))
    await expect(api.post('/operations.json', {})).rejects.toThrow('boom happened')
  })

  it('falls back to HTTP status when the body is not JSON', async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(mockResponse(422, null, true)))
    await expect(api.post('/operations.json', {})).rejects.toThrow('HTTP 422')
  })

  it('reads the error body only once', async () => {
    const json = vi.fn().mockResolvedValue({ error: 'once only' })
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue({
      ok: false, status: 422, headers: { get: () => null }, json,
    } as unknown as Response))
    await expect(api.post('/operations.json', {})).rejects.toThrow('once only')
    expect(json).toHaveBeenCalledTimes(1)
  })
})
