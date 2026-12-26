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
  { id: 1, name: 'Mistral', scopes: ['operations:create', 'types:read'], last_used_at: '2026-12-03 10:00', revoked_at: null, expires_at: null, created_at: '2026-12-01' },
  { id: 2, name: 'vecchio', scopes: ['types:read'], last_used_at: null, revoked_at: '2026-12-02', expires_at: null, created_at: '2026-11-01' },
  { id: 3, name: 'scaduto', scopes: ['types:read'], last_used_at: null, revoked_at: null, expires_at: '2020-01-01T00:00:00Z', created_at: '2019-12-01' },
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
    expect(wrapper.text()).toContain('scaduto')
    // revoke button on active (non-revoked) tokens: Mistral + scaduto
    const revokeButtons = wrapper.findAll('button').filter((b) => b.text() === 'Revoca')
    expect(revokeButtons.length).toBe(2)
  })

  it('creates a token with read-only scopes by default and shows the plain token once', async () => {
    mocks.post.mockResolvedValue({ id: 3, name: 'AI nuova', scopes: ['types:read'], token: 'PLAIN-TOKEN-123' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    await wrapper.find('#token-name').setValue('AI nuova')
    await wrapper.find('#token-create').trigger('click')
    await flushPromises()

    expect(mocks.post).toHaveBeenCalledWith('AI nuova', expect.arrayContaining(['types:read']), undefined)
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

    const values = wrapper.findAll('input[type="checkbox"]').map((i) => i.attributes('value')).filter(Boolean)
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

  it('groups scopes by type with a group checkbox per group', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    for (const key of ['operations', 'types', 'accounts', 'transfers', 'users']) {
      expect(wrapper.find(`#group-${key}`).exists()).toBe(true)
    }
    expect(wrapper.find('#group-withdrawals').exists()).toBe(false)
    expect(wrapper.text()).toContain('Operazioni')
    expect(wrapper.text()).toContain('Conti')
    expect(wrapper.text()).toContain('Trasferimenti')
  })

  it('group checkbox selects and deselects the whole group', async () => {
    mocks.post.mockResolvedValue({ id: 3, name: 't', scopes: [], token: 'T', created_at: '2026-12-03' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()
    await wrapper.find('#token-name').setValue('t')

    const group = wrapper.find('#group-accounts')
    expect((group.element as HTMLInputElement).checked).toBe(false)
    await group.setValue(true)
    expect((group.element as HTMLInputElement).checked).toBe(true)

    await wrapper.find('#token-create').trigger('click')
    await flushPromises()
    const scopes = mocks.post.mock.calls[0][1] as string[]
    expect(scopes).toEqual(expect.arrayContaining(['accounts:create', 'accounts:update', 'accounts:read']))

    // deselecting the group removes its scopes
    await wrapper.find('#group-accounts').setValue(false)
    await wrapper.find('#token-name').setValue('t')
    await wrapper.find('#token-create').trigger('click')
    await flushPromises()
    const scopes2 = mocks.post.mock.calls[1][1] as string[]
    expect(scopes2).not.toContain('accounts:read')
    expect(scopes2).not.toContain('accounts:create')
  })

  it('group checkbox is indeterminate when only some scopes of the group are selected', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    await wrapper.find('#scope-operations-create').setValue(true)
    const group = wrapper.find('#group-operations')
    expect((group.element as HTMLInputElement).indeterminate).toBe(true)
    expect((group.element as HTMLInputElement).checked).toBe(false)
  })

  it('"Tutti i permessi" selects everything and toggles back to none', async () => {
    mocks.post.mockResolvedValue({ id: 3, name: 't', scopes: [], token: 'T', created_at: '2026-12-03' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()
    await wrapper.find('#token-name').setValue('t')

    const all = wrapper.find('#scope-all')
    expect((all.element as HTMLInputElement).checked).toBe(false)
    await all.setValue(true)
    expect((all.element as HTMLInputElement).checked).toBe(true)

    await wrapper.find('#token-create').trigger('click')
    await flushPromises()
    const scopes = mocks.post.mock.calls[0][1] as string[]
    expect(scopes).toHaveLength(15)
    expect(scopes).toContain('users:read')
    expect(scopes).toContain('transfers:update')
    expect(scopes).toContain('recurrences:read')
    expect(scopes).toContain('recurrences:update')

    await wrapper.find('#scope-all').setValue(false)
    expect((wrapper.find('#scope-all').element as HTMLInputElement).checked).toBe(false)
    expect((wrapper.find('#scope-operations-read').element as HTMLInputElement).checked).toBe(false)
  })

  it('has an optional expiry date field and sends expires_at on create', async () => {
    mocks.post.mockResolvedValue({ id: 4, name: 't', scopes: ['types:read'], token: 'T', expires_at: '2027-01-31T23:59:59.000Z', created_at: '2026-12-20' })
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    const expires = wrapper.find('#token-expires')
    expect(expires.exists()).toBe(true)
    await wrapper.find('#token-name').setValue('t')
    await expires.setValue('2027-01-31')
    await wrapper.find('#token-create').trigger('click')
    await flushPromises()

    expect(mocks.post.mock.calls[0][2]).toBe('2027-01-31')
    expect(wrapper.text()).toMatch(/31\/0?1\/2027/)
  })

  it('shows "mai" for tokens without expiry', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()
    expect(wrapper.text()).toContain('mai')
  })

  it('without a name shows a clear error and does not call the API', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    await wrapper.find('#token-create').trigger('click')
    await flushPromises()

    expect(mocks.post).not.toHaveBeenCalled()
    expect(wrapper.text()).toContain('Inserisci un nome per il token')
  })

  it('links the api-operations.md doc in the repo', async () => {
    const wrapper = mount(ApiTokensView, { global: GLOBAL_STUBS })
    await flushPromises()

    const link = wrapper.find('a[href*="docs/api-operations.md"]')
    expect(link.exists()).toBe(true)
    expect(link.attributes('href')).toBe('https://github.com/alkcxy/BilancioFamiliare/blob/master/docs/api-operations.md')
    expect(link.attributes('target')).toBe('_blank')
  })
})
