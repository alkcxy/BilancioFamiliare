import { describe, it, expect, vi, beforeEach } from 'vitest'

vi.mock('../stores/auth', () => ({
  useAuthStore: () => ({ checkAnonymous: () => Promise.resolve(true) }),
}))

describe('clean URL routing (createWebHistory)', () => {
  beforeEach(() => {
    vi.resetModules()
    window.history.replaceState(null, '', '/')
  })

  it('push updates the real path without a hash', async () => {
    const { router } = await import('../router')
    await router.push('/operations/123')
    expect(window.location.pathname).toBe('/operations/123')
    expect(window.location.hash).toBe('')
    expect(router.currentRoute.value.fullPath).toBe('/operations/123')
  })

  it('resolves clean hrefs for route paths', async () => {
    const { router } = await import('../router')
    expect(router.resolve('/operations/123').href).toBe('/operations/123')
    expect(router.resolve({ name: 'operations-new' }).href).toBe('/operations/new')
  })

  it('supports browser back/forward', async () => {
    const { router } = await import('../router')
    await router.push('/operations')
    await router.push('/operations/123')
    expect(window.location.pathname).toBe('/operations/123')

    window.history.back()
    await vi.waitFor(() => {
      expect(window.location.pathname).toBe('/operations')
    })
    expect(router.currentRoute.value.fullPath).toBe('/operations')

    window.history.forward()
    await vi.waitFor(() => {
      expect(window.location.pathname).toBe('/operations/123')
    })
    expect(router.currentRoute.value.fullPath).toBe('/operations/123')
  })

  it('rewrites a legacy hash URL to a clean path on load', async () => {
    window.history.replaceState(null, '', '/#/operations/5')
    await import('../router')
    expect(window.location.pathname).toBe('/operations/5')
    expect(window.location.hash).toBe('')
  })

  it('rewrites a legacy root hash URL to /', async () => {
    window.history.replaceState(null, '', '/#/')
    await import('../router')
    expect(window.location.pathname).toBe('/')
    expect(window.location.hash).toBe('')
  })

  it('does not touch URLs that are already clean', async () => {
    window.history.replaceState(null, '', '/types/3?x=1')
    await import('../router')
    expect(window.location.pathname).toBe('/types/3')
    expect(window.location.search).toBe('?x=1')
  })

  it('ignores cross-origin protocol-relative legacy hashes without throwing', async () => {
    window.history.replaceState(null, '', '/#//evil.com')
    await expect(import('../router')).resolves.toBeDefined()
    expect(window.location.pathname).toBe('/')
    expect(window.location.hash).toBe('#//evil.com')
  })

  it('preserves the query string from a legacy hash URL', async () => {
    window.history.replaceState(null, '', '/#/operations/5?x=1')
    await import('../router')
    expect(window.location.pathname).toBe('/operations/5')
    expect(window.location.search).toBe('?x=1')
    expect(window.location.hash).toBe('')
  })

  it('keeps the outer query of a nested legacy hash without throwing', async () => {
    window.history.replaceState(null, '', '/#/?x=1#/operations/5')
    await expect(import('../router')).resolves.toBeDefined()
    expect(window.location.search).toBe('?x=1')
  })
})
