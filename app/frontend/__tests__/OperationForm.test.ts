import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { nextTick } from 'vue'
import OperationForm from '../views/operations/OperationForm.vue'

const mocks = vi.hoisted(() => ({
  opPost: vi.fn().mockResolvedValue({ id: 99 }),
  opPut: vi.fn().mockResolvedValue({ id: 5 }),
  opGet: vi.fn(),
  wdGetList: vi.fn(),
  apiPost: vi.fn(),
  route: { params: {} as Record<string, string>, query: {} as Record<string, string> },
}))

vi.mock('vue-router', () => ({
  useRouter: () => ({ push: vi.fn() }),
  useRoute: () => mocks.route,
}))

vi.mock('../stores/auth', () => ({
  useAuthStore: () => ({ currentUser: { id: 1, name: 'Tester', email: 'tester@test.com' } }),
}))

const SPESA_PARENT = { id: 99, name: 'Spesa', description: null, master_type_id: null, master_type: null, created_at: '', updated_at: '', url: '' }
// Alimentari is self-referential (master_type_id === its own id) — standalone, must be selectable
const ALIMENTARI = { id: 1, name: 'Alimentari', description: null, master_type_id: 1, master_type: null, created_at: '', updated_at: '', url: '' }

const TYPES = [
  // parent type (has children) — should NOT be shown
  SPESA_PARENT,
  // standalone self-referential — selectable
  ALIMENTARI,
  // child of Spesa — selectable
  { id: 2, name: 'Ristorante', description: null, master_type_id: 99, master_type: SPESA_PARENT, created_at: '', updated_at: '', url: '' },
  // inactive — must NOT be selectable
  { id: 3, name: 'Disabilitata', description: null, master_type_id: 3, disabled: true, master_type: null, created_at: '', updated_at: '', url: '' },
]

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve(TYPES) },
}))

vi.mock('../services/userService', () => ({
  userService: {
    getList: () => Promise.resolve([
      { id: 1, name: 'Tester', email: 'a@a.com', blocked: false, created_at: '', updated_at: '', url: '' },
      { id: 2, name: 'Altro', email: 'b@b.com', blocked: false, created_at: '', updated_at: '', url: '' },
    ]),
  },
}))

vi.mock('../services/operationService', () => ({
  operationService: {
    post: mocks.opPost,
    put: mocks.opPut,
    get: mocks.opGet,
    spending_limit_cap: vi.fn().mockReturnValue(null),
    spending_limit_amount: vi.fn().mockReturnValue(null),
    month: vi.fn().mockResolvedValue([]),
    year: vi.fn().mockResolvedValue([]),
  },
}))

const WITHDRAWALS = [
  { id: 3, amount: 200, date: '2026-01-10', note: 'Contanti', year: 2026, month: 1, day: 10, user_id: 1, complete: false, archive: false, user: { id: 1, name: 'Tester' }, created_at: '', updated_at: '', url: '', remaining: 160 },
  { id: 4, amount: 100, date: '2026-01-05', note: 'FONDO', year: 2026, month: 1, day: 5, user_id: 2, complete: false, archive: false, user: { id: 2, name: 'Altro' }, created_at: '', updated_at: '', url: '', remaining: 50 },
  { id: 5, amount: 80, date: '2026-01-03', note: 'ESaurito', year: 2026, month: 1, day: 3, user_id: 1, complete: false, archive: false, user: { id: 1, name: 'Tester' }, created_at: '', updated_at: '', url: '', remaining: 0 },
]

vi.mock('../services/withdrawalService', () => ({
  withdrawalService: { getList: mocks.wdGetList },
}))

vi.mock('../lib/api', () => ({
  api: { post: mocks.apiPost },
}))

const GLOBAL_STUBS = {
  stubs: {
    FormRepeater: { template: '<div />' },
    RouterLink: { template: '<a><slot /></a>' },
  },
}

async function mountForm() {
  const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
  await flushPromises()
  return wrapper
}

describe('OperationForm', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.opPost.mockResolvedValue({ id: 99 })
    mocks.opPut.mockResolvedValue({ id: 5 })
    mocks.wdGetList.mockResolvedValue(WITHDRAWALS)
    mocks.apiPost.mockResolvedValue([])
    mocks.route.params = {}
    mocks.route.query = {}
  })

  describe('sign inference from negative amount', () => {
    it('sets sign to "-" and flips amount to positive when user types a negative number', async () => {
      const wrapper = await mountForm()

      await wrapper.find('#op-amount').setValue(-42)
      await nextTick()

      expect((wrapper.find('#op-sign').element as HTMLSelectElement).value).toBe('-')
      expect((wrapper.find('#op-amount').element as HTMLInputElement).value).toBe('42')
    })

    it('does not change positive amount or sign', async () => {
      const wrapper = await mountForm()

      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('#op-amount').setValue(10)
      await nextTick()

      expect((wrapper.find('#op-sign').element as HTMLSelectElement).value).toBe('+')
      expect((wrapper.find('#op-amount').element as HTMLInputElement).value).toBe('10')
    })
  })

  describe('current user pre-fill', () => {
    it('pre-fills userId with the logged-in user on mount', async () => {
      const wrapper = await mountForm()

      expect((wrapper.find('#op-user').element as HTMLSelectElement).value).toBe('1')
    })
  })

  describe('shortcut query params (create mode)', () => {
    it('pre-fills amount and note from query params', async () => {
      mocks.route.query = { amount: '12.5', note: 'Spesa settimanale' }
      const wrapper = await mountForm()

      expect((wrapper.find('#op-amount').element as HTMLInputElement).value).toBe('12.5')
      expect((wrapper.find('#op-note').element as HTMLTextAreaElement).value).toBe('Spesa settimanale')
    })

    it('ignores invalid or non-positive amount in query params', async () => {
      mocks.route.query = { amount: '-5' }
      const wrapper = await mountForm()
      expect((wrapper.find('#op-amount').element as HTMLInputElement).value).toBe('')

      mocks.route.query = { amount: 'abc' }
      const wrapper2 = await mountForm()
      expect((wrapper2.find('#op-amount').element as HTMLInputElement).value).toBe('')
    })

    it('pre-fills type, sign and user from query params', async () => {
      mocks.route.query = { type_id: '1', sign: '-', user_id: '2' }
      const wrapper = await mountForm()

      expect((wrapper.find('#op-type').element as HTMLInputElement).value).toBe('Alimentari')
      expect((wrapper.find('#op-sign').element as HTMLSelectElement).value).toBe('-')
      expect((wrapper.find('#op-user').element as HTMLSelectElement).value).toBe('2')
    })
  })

    it('ignores an invalid sign in query params', async () => {
      mocks.route.query = { sign: 'foo' }
      const wrapper = await mountForm()

      expect((wrapper.vm.$.setupState as any).sign).toBe('')
      expect((wrapper.find('#op-sign').element as HTMLSelectElement).value).toBe('')
    })

    it('ignores a user_id that is not a known user and falls back to the current user', async () => {
      mocks.route.query = { user_id: '999' }
      const wrapper = await mountForm()

      expect((wrapper.find('#op-user').element as HTMLSelectElement).value).toBe('1')
    })

    it('applies a valid user_id from query params', async () => {
      mocks.route.query = { user_id: '2' }
      const wrapper = await mountForm()

      expect((wrapper.find('#op-user').element as HTMLSelectElement).value).toBe('2')
    })

  describe('searchable type field', () => {
    it('renders a text input for type search', async () => {
      const wrapper = await mountForm()
      expect(wrapper.find('input#op-type').exists()).toBe(true)
    })

    it('shows flat dropdown on focus: standalone and children visible, parents excluded', async () => {
      const wrapper = await mountForm()
      await wrapper.find('#op-type').trigger('focus')
      await nextTick()

      const labels = wrapper.findAll('.list-group-item').map((i) => i.text())
      // parent with children must not appear
      expect(labels).not.toContain('Spesa')
      // child shown with parent prefix
      expect(labels).toContain('Spesa > Ristorante')
      // standalone leaf shown as-is
      expect(labels).toContain('Alimentari')
    })

    it('all visible items are selectable (no pointer-events:none)', async () => {
      const wrapper = await mountForm()
      await wrapper.find('#op-type').trigger('focus')
      await nextTick()

      const items = wrapper.findAll('.list-group-item')
      items.forEach((item) => {
        expect(item.attributes('style') ?? '').not.toContain('pointer-events')
      })
    })

    it('filters to matching leaves with full prefix when typing', async () => {
      const wrapper = await mountForm()
      await wrapper.find('#op-type').trigger('focus')
      await wrapper.find('#op-type').setValue('Rist')
      await nextTick()

      const items = wrapper.findAll('.list-group-item')
      const labels = items.map((i) => i.text())
      expect(labels).toContain('Spesa > Ristorante')
      expect(labels).not.toContain('Spesa')
    })

    it('hides dropdown after selection', async () => {
      const wrapper = await mountForm()
      await wrapper.find('#op-type').trigger('focus')
      await nextTick()
      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()

      expect(wrapper.find('.list-group').exists()).toBe(false)
    })

    it('resolves typeId from exact label match on submit', async () => {
      const wrapper = await mountForm()

      await wrapper.find('#op-type').setValue('Spesa > Ristorante')
      await nextTick()
      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ type_id: 2 }))
    })
  })

  describe('duplicate detection', () => {
    function setupDuplicateMock(matches: object[] = [], contextual: object[] = []) {
      mocks.apiPost
        .mockResolvedValueOnce([{ index: 0, matches }])
        .mockResolvedValueOnce(contextual)
    }

    it('triggers after debounce when only typeId is set (no amount yet)', async () => {
      vi.useFakeTimers()
      setupDuplicateMock()

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()

      vi.advanceTimersByTime(700)
      await flushPromises()

      expect(mocks.apiPost).toHaveBeenCalledWith(
        '/operations/check_duplicates.json',
        expect.objectContaining({ rows: expect.any(Array) }),
      )
      vi.useRealTimers()
    })

    it('calls check_contextual automatically after check_duplicates', async () => {
      vi.useFakeTimers()
      setupDuplicateMock()

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-amount').setValue(42)
      await nextTick()

      vi.advanceTimersByTime(700)
      await flushPromises()

      expect(mocks.apiPost).toHaveBeenCalledWith(
        '/operations/check_contextual.json',
        expect.objectContaining({ row: expect.any(Object), exclude_ids: expect.any(Array) }),
      )
      vi.useRealTimers()
    })

    it('shows probable duplicate alert when API returns a probable match', async () => {
      vi.useFakeTimers()
      const match = { id: 1, amount: 42, date: '2025-01-01', note: 'Esselunga', kind: 'probable' as const }
      setupDuplicateMock([match])

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-amount').setValue(42)
      await nextTick()

      vi.advanceTimersByTime(700)
      await flushPromises()

      expect(wrapper.text()).toContain('Probabile duplicato')
      vi.useRealTimers()
    })

    it('renders "Apri" links with clean URLs (no hash prefix)', async () => {
      vi.useFakeTimers()
      const match = { id: 7, amount: 42, date: '2025-01-01', note: 'Esselunga', kind: 'probable' as const }
      setupDuplicateMock([match])

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-amount').setValue(42)
      await nextTick()

      vi.advanceTimersByTime(700)
      await flushPromises()

      const link = wrapper.find('a[target="_blank"]')
      expect(link.exists()).toBe(true)
      expect(link.attributes('href')).toBe('/operations/7')
      vi.useRealTimers()
    })

    it('shows "da verificare" alert for possible matches', async () => {
      vi.useFakeTimers()
      const match = { id: 2, amount: 42, date: '2025-01-02', note: 'Esselunga', kind: 'possible' as const }
      setupDuplicateMock([match])

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-amount').setValue(42)
      await nextTick()

      vi.advanceTimersByTime(700)
      await flushPromises()

      expect(wrapper.text()).toContain('Da verificare')
      vi.useRealTimers()
    })

    it('shows contextual matches with "Stesso mese" badge', async () => {
      vi.useFakeTimers()
      const ctx = { id: 5, amount: 40, date: '2025-01-10', note: 'Lidl', kind: 'contextual' as const }
      setupDuplicateMock([], [ctx])

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-amount').setValue(42)
      await nextTick()

      vi.advanceTimersByTime(700)
      await flushPromises()

      expect(wrapper.text()).toContain('Stesso mese')
      vi.useRealTimers()
    })

    it('stops the duplicate check after unmount while the API call is in flight', async () => {
      vi.useFakeTimers()
      const warnSpy = vi.spyOn(console, 'warn').mockImplementation(() => {})
      let resolveCheck!: (v: unknown) => void
      mocks.apiPost.mockReturnValueOnce(new Promise((r) => { resolveCheck = r }))

      const wrapper = mount(OperationForm, { global: GLOBAL_STUBS })
      await flushPromises()

      await wrapper.find('#op-amount').setValue(42)
      await nextTick()
      vi.advanceTimersByTime(700)
      await nextTick()

      wrapper.unmount()
      resolveCheck([{ index: 0, matches: [] }])
      await flushPromises()

      expect(mocks.apiPost).toHaveBeenCalledTimes(1)
      expect(warnSpy.mock.calls.flat().join(' ')).not.toMatch(/unmount/i)
      warnSpy.mockRestore()
      vi.useRealTimers()
    })
  })

  describe('withdrawal manual selection', () => {
    async function fillRequiredFields(wrapper: Awaited<ReturnType<typeof mountForm>>) {
      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()
      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
    }

    function selectedIds(wrapper: Awaited<ReturnType<typeof mountForm>>): string[] {
      return wrapper.findAll('#op-withdrawals-list li').map((li) => li.attributes('data-withdrawal-id')!)
    }

    it('shows the withdrawals section only for expenses and selects nothing by default', async () => {
      const wrapper = await mountForm()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)

      await wrapper.find('#op-sign').setValue('+')
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)

      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(true)
      expect(wrapper.find('#op-withdrawals-list').exists()).toBe(false)
      expect(wrapper.find('#coverage-hint').exists()).toBe(false)
    })

    it('submits freely with an empty withdrawal_ids array when nothing is selected', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '-', withdrawal_ids: [] }))
    })

    it('adds a withdrawal via the select and sends its id', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-withdrawal-add').setValue('4')
      await nextTick()

      expect(selectedIds(wrapper)).toEqual(['4'])

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ withdrawal_ids: [4] }))
    })

    it('accumulates multiple withdrawals and disables already-selected options', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-withdrawal-add').setValue('4')
      await wrapper.find('#op-withdrawal-add').setValue('3')
      await nextTick()

      expect(selectedIds(wrapper)).toEqual(['4', '3'])
      const opt4 = wrapper.findAll('#op-withdrawal-add option').find((o) => o.attributes('value') === '4')!
      expect(opt4.attributes('disabled')).toBeDefined()

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ withdrawal_ids: [4, 3] }))
    })

    it('does not offer withdrawals with no remaining amount', async () => {
      const wrapper = await mountForm()
      await wrapper.find('#op-sign').setValue('-')
      const values = wrapper.findAll('#op-withdrawal-add option').map((o) => o.attributes('value'))
      expect(values).not.toContain('5')
      expect(values).toContain('4')
      expect(values).toContain('3')
    })

    it('removes a selected withdrawal with its remove button', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-withdrawal-add').setValue('4')
      await nextTick()
      expect(selectedIds(wrapper)).toEqual(['4'])

      await wrapper.find('[data-remove-withdrawal="4"]').trigger('click')
      await nextTick()
      expect(wrapper.find('#op-withdrawals-list').exists()).toBe(false)

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ withdrawal_ids: [] }))
    })

    it('shows a green coverage hint above the list when the selection covers the amount', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-amount').setValue(40)
      await wrapper.find('#op-withdrawal-add').setValue('4') // remaining 50 >= 40
      await nextTick()

      const hint = wrapper.find('#coverage-hint')
      expect(hint.exists()).toBe(true)
      expect(hint.classes()).toContain('alert-success')
      expect(hint.text()).toContain('coprono')
      const list = wrapper.find('#op-withdrawals-list')
      expect(hint.element.compareDocumentPosition(list.element) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
    })

    it('shows a yellow hint above the list and blocks submit when the selection is not enough', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-amount').setValue(500)
      await wrapper.find('#op-withdrawal-add').setValue('4')
      await wrapper.find('#op-withdrawal-add').setValue('3') // 50 + 160 = 210 < 500
      await nextTick()

      const hint = wrapper.find('#coverage-hint')
      expect(hint.classes()).toContain('alert-warning')
      expect(hint.text()).toContain('non coprono')
      expect(hint.text()).toContain('290,00')
      const list = wrapper.find('#op-withdrawals-list')
      expect(hint.element.compareDocumentPosition(list.element) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).not.toHaveBeenCalled()
      expect(wrapper.text()).toContain("non coprono l'importo")
    })

    it('sends an empty withdrawal_ids array for income even if amount is set', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '+', withdrawal_ids: [] }))
    })

    it('pre-fills the existing links in edit mode and sends them on update', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Spesa', sign: '-', amount: 30, type_id: 1, user_id: 1,
        year: 2026, month: 1, day: 11, withdrawal_ids: [3],
        withdrawals: [{ id: 3, date: '2026-01-10', amount: 200, remaining: 160 }],
      })
      const wrapper = await mountForm()
      await flushPromises()

      expect(selectedIds(wrapper)).toEqual(['3'])

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ withdrawal_ids: [3] }))
    })

    it('allows unlinking all withdrawals in edit mode', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Spesa', sign: '-', amount: 30, type_id: 1, user_id: 1,
        year: 2026, month: 1, day: 11, withdrawal_ids: [4],
      })
      const wrapper = await mountForm()
      await flushPromises()

      await wrapper.find('[data-remove-withdrawal="4"]').trigger('click')
      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ withdrawal_ids: [] }))
    })
  })
})

describe('inactive categories', () => {
  it('does not offer inactive categories in the type suggestions', async () => {
    const wrapper = await mountForm()
    await flushPromises()
    const input = wrapper.find('#op-type')
    await input.setValue('')
    await input.trigger('focus')
    await nextTick()
    const labels = wrapper.findAll('ul li').map((li) => li.text())
    expect(labels.some((l) => l.includes('Alimentari'))).toBe(true)
    expect(labels.some((l) => l.includes('Disabilitata'))).toBe(false)
  })
})
