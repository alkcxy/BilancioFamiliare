import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import ApiTokensView from '../views/ApiTokensView.vue'
import type { ApiToken } from '../types'

const mocks = vi.hoisted(() => ({
  getList: vi.fn(),
  post: vi.fn(),
  del: vi.fn(),
}))

vi.mock('../services/apiTokenService', () => ({
  apiTokenService: { getList: mocks.getList, post: mocks.post, delete: mocks.del },
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

const TOKENS: ApiToken[] = [
  { id: 1, name: 'Mistral', scopes: ['operations:create', 'types:read'], last_used_at: '2026-12-03 10:00', revoked_at: null, created_at: '2026-12-01' },
  { id: 2, name: 'vecchio', scopes: ['types:read'], last_used_at: null, revoked_at: '2026-12-02', created_at: '2026-11-01' },
]

describe('ApiTokensView', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    vi.stubGlobal('confirm', vi.fn(() => true))
    mocks.getList.mockResolvedValue(TOKENS.map((t) => ({ ...t })))
    mocks.del.mockResolvedValue(undefined)
  })

  it('lists own tokens with name, scopes and revoked state, never the plain token', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Mistral')
    expect(wrapper.text()).toContain('operations:create')
    expect(wrapper.text()).toContain('revocato')
    expect(wrapper.text()).not.toContain('token_digest')
    // revoke button only on active tokens
    const revokeButtons = wrapper.findAll('button').filter((b) => b.text() === 'Revoca')
    expect(revokeButtons.length).toBe(1)
  })

  it('creates a token with read-only scopes by default and shows the plain token once', async () => {
    mocks.post.mockResolvedValue({ id: 3, name: 'AI nuova', scopes: ['types:read'], token: 'PLAIN-TOKEN-123' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    await wrapper.find('#token-name').setValue('AI nuova')
    await wrapper.find('#token-create').trigger('click')
    await flushPromises()

    expect(mocks.post).toHaveBeenCalledWith('AI nuova', expect.arrayContaining(['types:read']))
    expect(mocks.post.mock.calls[0][1]).not.toContain('operations:create')
    expect(wrapper.text()).toContain('PLAIN-TOKEN-123')
    // the plain token is not persisted in the list
    expect(wrapper.text()).not.toContain('token_digest')
  })

  it('copies the plain token to the clipboard with the copy button', async () => {
    const writeText = vi.fn().mockResolvedValue(undefined)
    Object.defineProperty(window.navigator, 'clipboard', { value: { writeText }, configurable: true })

    mocks.post.mockResolvedValue({ id: 3, name: 'AI nuova', scopes: ['types:read'], token: 'PLAIN-TOKEN-123' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    await wrapper.find('#token-name').setValue('AI nuova')
    await wrapper.find('#token-create').trigger('click')
    await flushPromises()
    expect(wrapper.find('#copy-token').exists()).toBe(true)

    const copyButton = wrapper.find('#copy-token')
    expect(copyButton.exists()).toBe(true)
    expect(copyButton.attributes('title')).toBe('Copia negli appunti')
    expect(copyButton.text()).not.toContain('Copia')

    await copyButton.trigger('click')
    await flushPromises()

    expect(writeText).toHaveBeenCalledWith('PLAIN-TOKEN-123')
    expect(wrapper.find('#copy-token').text()).toBe('✓')
  })

  it('revokes a token and marks it revocato, keeping the row for audit', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    const revokeButton = wrapper.findAll('button').find((b) => b.text() === 'Revoca')!
    await revokeButton.trigger('click')
    await flushPromises()

    expect(mocks.del).toHaveBeenCalledWith(1)
    expect(wrapper.text()).toContain('Mistral')
    const revokedBadges = wrapper.findAll('.badge.bg-danger').map((b) => b.text())
    expect(revokedBadges).toEqual(['revocato', 'revocato'])
  })

  it('shows an error and keeps the row when revocation fails', async () => {
    mocks.del.mockRejectedValue(new Error('server down'))
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    const revokeButton = wrapper.findAll('button').find((b) => b.text() === 'Revoca')!
    await revokeButton.trigger('click')
    await flushPromises()

    expect(wrapper.text()).toContain('server down')
    expect(wrapper.findAll('.badge.bg-danger').length).toBe(1) // solo il vecchio revocato
  })

  it('shows an error when the initial list load fails', async () => {
    mocks.getList.mockRejectedValue(new Error('rete giu'))
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('rete giu')
  })

  it('offers accounts:* and transfers:* scopes in the checkboxes, and never any destroy scope', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    const values = wrapper.findAll('input[type="checkbox"]').map((i) => i.attributes('value'))
    for (const s of ['accounts:read', 'accounts:create', 'accounts:update', 'transfers:read', 'transfers:create', 'transfers:update']) {
      expect(values).toContain(s)
    }
    expect(values.some((v) => v!.includes('destroy'))).toBe(false)
  })

  it('create does not re-fetch the list (uses the POST response)', async () => {
    mocks.post.mockResolvedValue({ id: 3, name: 'AI nuova', scopes: ['types:read'], token: 'T', created_at: '2026-12-03' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(mocks.getList).toHaveBeenCalledTimes(1)

    await wrapper.find('#token-name').setValue('AI nuova')
    await wrapper.find('#token-create').trigger('click')
    await flushPromises()

    expect(mocks.getList).toHaveBeenCalledTimes(1)
    expect(wrapper.text()).toContain('AI nuova')
  })
})
