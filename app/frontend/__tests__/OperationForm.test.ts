import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { nextTick } from 'vue'
import OperationForm from '../views/operations/OperationForm.vue'

const mocks = vi.hoisted(() => ({
  opPost: vi.fn().mockResolvedValue({ id: 99 }),
  opPut: vi.fn().mockResolvedValue({ id: 5 }),
  opGet: vi.fn(),
  opSuppress: vi.fn(),
  opUnsuppress: vi.fn(),
  wdGetList: vi.fn(),
  wdIncomeCandidates: vi.fn(),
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
    suppress: mocks.opSuppress,
    unsuppress: mocks.opUnsuppress,
    spendingLimitStatus: vi.fn().mockResolvedValue({ cap: null, total_month: 0, avg_month: 0, limit: null, roof: null }),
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
  withdrawalService: { getListAllPages: mocks.wdGetList, incomeCandidates: mocks.wdIncomeCandidates },
}))

const ACCOUNTS = [
  { id: 7, name: 'Conto UniCredit', kind: 'bank', created_at: '', updated_at: '', url: '' },
  { id: 8, name: 'Carta Revolut', kind: 'bank', created_at: '', updated_at: '', url: '' },
  { id: 9, name: 'Cassa contanti', kind: 'cash', created_at: '', updated_at: '', url: '' },
]

vi.mock('../services/accountService', () => ({
  accountService: { getList: () => Promise.resolve(ACCOUNTS) },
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

  afterEach(() => {
    // a failing test must not leak fake timers into the next ones
    vi.useRealTimers()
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

      expect((wrapper.vm.$ as any).setupState.sign).toBe('')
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

    it('offers the accounts in a select and sends the selected account_id on submit', async () => {
      const wrapper = await mountForm()

      const select = wrapper.find('#op-account')
      expect(select.exists()).toBe(true)
      const options = select.findAll('option')
      expect(options.map((o) => o.text())).toEqual(['Nessuno', 'Conto UniCredit', 'Carta Revolut', 'Cassa contanti'])

      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()
      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
      await wrapper.find('#op-account').setValue('7')
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ type_id: 1, account_id: 7 }))
    })

    it('sends account_id null when no account is selected', async () => {
      const wrapper = await mountForm()

      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()
      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ account_id: null }))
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

  describe('cash account and withdrawal auto-selection', () => {
    async function fillRequiredFields(wrapper: Awaited<ReturnType<typeof mountForm>>) {
      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()
      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
    }

    function selectedIds(wrapper: Awaited<ReturnType<typeof mountForm>>): string[] {
      return wrapper.findAll('#op-withdrawals-list li').map((li) => li.attributes('data-withdrawal-id')!)
    }

    it('has no cash workflow without a cash account: no list, no hint, free submit with []', async () => {
      const wrapper = await mountForm()
      expect(wrapper.find('#op-use-cash').exists()).toBe(false)

      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
      await wrapper.find('#op-account').setValue('7') // non-cash account
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)
      expect(wrapper.find('#coverage-hint').exists()).toBe(false)

      await wrapper.find('#op-type').setValue('Alimentari')
      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '-', account_id: 7, withdrawal_ids: [] }))
    })

    it('skips the withdrawal workflow in the new cash flow (date >= opening_date)', async () => {
      const cash = ACCOUNTS.find((a) => a.id === 9) as (typeof ACCOUNTS)[number] & { opening_date?: string }
      const prev = cash.opening_date
      cash.opening_date = '2020-01-01'
      try {
        const wrapper = await mountForm()
        await fillRequiredFields(wrapper)
        await wrapper.find('#op-account').setValue('9')
        await wrapper.find('#op-amount').setValue(100)
        await nextTick()
        expect(wrapper.find('#op-withdrawals').exists()).toBe(false)
        expect(wrapper.find('#coverage-hint').exists()).toBe(false)

        await wrapper.find('form').trigger('submit')
        await flushPromises()
        expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ account_id: 9, withdrawal_ids: [] }))
      } finally {
        cash.opening_date = prev
      }
    })

    it('shows the withdrawal workflow for an expense only when a cash account is selected', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)

      await wrapper.find('#op-account').setValue('9') // cash account
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(true)

      await wrapper.find('#op-sign').setValue('+')
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)
    })

    it('auto-selects withdrawals FIFO by date once the flag is on, stopping when covered', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(40) // id 4 (2026-01-05, remaining 50) covers alone
      await nextTick()

      expect(wrapper.find('#op-withdrawals').exists()).toBe(true)
      expect(selectedIds(wrapper)).toEqual(['4'])

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ withdrawal_ids: [4] }))
    })

    it('accumulates withdrawals in date order until the amount is covered', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(100) // id 4 (50) + id 3 (160)
      await nextTick()

      expect(selectedIds(wrapper)).toEqual(['4', '3'])

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ withdrawal_ids: [4, 3] }))
    })

    it('shows a green coverage hint above the list when covered', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(40)
      await nextTick()

      const hint = wrapper.find('#coverage-hint')
      expect(hint.exists()).toBe(true)
      expect(hint.classes()).toContain('alert-success')
      expect(hint.text()).toContain('coprono')
      const list = wrapper.find('#op-withdrawals-list')
      expect(hint.element.compareDocumentPosition(list.element) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
    })

    it('selects all spendable withdrawals, shows a yellow hint above the list and blocks submit when not enough', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(500) // 50 + 160 = 210 < 500
      await nextTick()

      expect(selectedIds(wrapper)).toEqual(['4', '3'])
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

    it('loads the picker withdrawals via getList with the selected user id', async () => {
      const wrapper = await mountForm() // create mode defaults to current user id 1
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(100)
      await nextTick()

      expect(mocks.wdGetList).toHaveBeenCalledWith(1)
      expect(selectedIds(wrapper)).toEqual(['4', '3'])
    })

    it('reloads withdrawals for the newly selected user and prunes selections that no longer belong to them', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Spesa', sign: '-', amount: 30, type_id: 1, user_id: 1, account_id: 9,
        year: 2026, month: 1, day: 11, withdrawal_ids: [3, 4],
      })
      const wrapper = await mountForm()
      await flushPromises()
      expect(mocks.wdGetList).toHaveBeenCalledWith(1)
      expect(selectedIds(wrapper)).toEqual(['4', '3'])

      // user 2 owns only withdrawal id 4 in this mock
      mocks.wdGetList.mockResolvedValue([WITHDRAWALS[1]])
      await wrapper.find('#op-user').setValue('2')
      await flushPromises()

      expect(mocks.wdGetList).toHaveBeenLastCalledWith(2)
      expect(selectedIds(wrapper)).toEqual(['4']) // id 3 pruned: not in user 2's withdrawals
    })

    it('clears the auto-selected withdrawals when the account is switched away from cash in create mode', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(40) // selects withdrawal id 4
      await nextTick()
      expect(selectedIds(wrapper)).toEqual(['4'])

      await wrapper.find('#op-account').setValue('7')
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ account_id: 7, withdrawal_ids: [] }))
    })

    it('sends an empty withdrawal_ids array for income', async () => {
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '+', withdrawal_ids: [] }))
    })

    it('offers existing withdrawals for a cash income and sends the chosen withdrawal_id', async () => {
      vi.useFakeTimers()
      mocks.wdIncomeCandidates.mockResolvedValue([
        { id: 42, date: '2026-02-01', note: 'Prelievo bancomat', amount: 100, user_id: 1, account_id: 9, auto: false },
      ])
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(100)
      await vi.advanceTimersByTimeAsync(400)
      await flushPromises()

      expect(mocks.wdIncomeCandidates).toHaveBeenCalledWith(1, 100, null)
      const select = wrapper.find('#op-income-withdrawal')
      expect(select.exists()).toBe(true)

      await select.setValue('42')
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '+', withdrawal_ids: [42] }))
      wrapper.unmount()
    })

    it('sends empty withdrawal_ids for a cash income when no existing withdrawal is chosen', async () => {
      vi.useFakeTimers()
      mocks.wdIncomeCandidates.mockResolvedValue([])
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(100)
      await vi.advanceTimersByTimeAsync(400)
      await flushPromises()

      expect(wrapper.find('#op-income-withdrawal').exists()).toBe(true)
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '+', withdrawal_ids: [] }))
      wrapper.unmount()
    })

    it('stays usable and sends empty withdrawal_ids when the candidates request fails', async () => {
      vi.useFakeTimers()
      mocks.wdIncomeCandidates.mockRejectedValue(new Error('HTTP 500'))
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-amount').setValue(100)
      await vi.advanceTimersByTimeAsync(400)
      await flushPromises()

      expect(wrapper.find('#op-income-withdrawal').exists()).toBe(true)
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '+', withdrawal_ids: [] }))
      wrapper.unmount()
    })

    it('does not show the existing-withdrawal select for an income on a non-cash account', async () => {
      vi.useFakeTimers()
      const wrapper = await mountForm()
      await fillRequiredFields(wrapper)
      await wrapper.find('#op-sign').setValue('+')
      await wrapper.find('#op-account').setValue('7')
      await vi.advanceTimersByTimeAsync(400)
      await flushPromises()

      expect(wrapper.find('#op-income-withdrawal').exists()).toBe(false)
      wrapper.unmount()
    })

    it('clears the income withdrawal selection when the user changes to one that does not own it', async () => {
      vi.useFakeTimers()
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Versamento', sign: '+', amount: 100, type_id: 1, user_id: 1, account_id: 9,
        year: 2026, month: 1, day: 11, withdrawal_ids: [3],
        withdrawals: [{ id: 3, date: '2026-01-10', amount: 100, remaining: 100 }],
      })
      mocks.wdIncomeCandidates.mockResolvedValue([])
      const wrapper = await mountForm()
      await flushPromises()
      expect((wrapper.find('#op-income-withdrawal').element as HTMLSelectElement).value).toBe('3')

      // user 2 owns only withdrawal id 4 in this mock: id 3 must be dropped
      mocks.wdGetList.mockResolvedValue([WITHDRAWALS[1]])
      await wrapper.find('#op-user').setValue('2')
      await flushPromises()
      await vi.advanceTimersByTimeAsync(400)
      await flushPromises()

      expect((wrapper.find('#op-income-withdrawal').element as HTMLSelectElement).selectedIndex).toBe(0)
      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ user_id: 2, withdrawal_ids: [] }))
      wrapper.unmount()
    })

    it('pre-selects the linked withdrawal in edit mode and passes operation_id to the candidates', async () => {
      vi.useFakeTimers()
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Versamento', sign: '+', amount: 100, type_id: 1, user_id: 1, account_id: 9,
        year: 2026, month: 1, day: 11, withdrawal_ids: [3],
        withdrawals: [{ id: 3, date: '2026-01-10', amount: 100, remaining: 100 }],
      })
      mocks.wdIncomeCandidates.mockResolvedValue([
        { id: 3, date: '2026-01-10', note: 'Contanti', amount: 100, user_id: 1, account_id: null, auto: true },
      ])
      const wrapper = await mountForm()
      await vi.advanceTimersByTimeAsync(400)
      await flushPromises()

      const select = wrapper.find('#op-income-withdrawal')
      expect(select.exists()).toBe(true)
      expect((select.element as HTMLSelectElement).value).toBe('3')
      expect(mocks.wdIncomeCandidates).toHaveBeenCalledWith(1, 100, 5)

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ sign: '+', withdrawal_ids: [3] }))
      wrapper.unmount()
    })

    it('pre-fills the existing links in edit mode when the account is cash', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Spesa', sign: '-', amount: 30, type_id: 1, user_id: 1, account_id: 9,
        year: 2026, month: 1, day: 11, withdrawal_ids: [3],
        withdrawals: [{ id: 3, date: '2026-01-10', amount: 200, remaining: 160 }],
      })
      const wrapper = await mountForm()
      await flushPromises()

      expect(wrapper.find('#op-use-cash').exists()).toBe(false)
      expect(selectedIds(wrapper)).toEqual(['3'])

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ withdrawal_ids: [3] }))
    })

    it('shows no withdrawal list in edit mode when the account is not cash', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Spesa', sign: '-', amount: 30, type_id: 1, user_id: 1, account_id: 7,
        year: 2026, month: 1, day: 11, withdrawal_ids: [3],
      })
      const wrapper = await mountForm()
      await flushPromises()

      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ withdrawal_ids: [] }))
    })

    it('clears withdrawal_ids when the account is changed away from cash in edit mode', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({
        id: 5, note: 'Spesa', sign: '-', amount: 30, type_id: 1, user_id: 1, account_id: 9,
        year: 2026, month: 1, day: 11, withdrawal_ids: [4],
      })
      const wrapper = await mountForm()
      await flushPromises()
      expect(selectedIds(wrapper)).toEqual(['4'])

      await wrapper.find('#op-account').setValue('7')
      await nextTick()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)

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

  describe('from_planned / recurrence wiring', () => {
    beforeEach(() => {
      vi.clearAllMocks()
      mocks.route.params = {}
      mocks.route.query = {}
      mocks.wdGetList.mockResolvedValue(WITHDRAWALS)
      mocks.apiPost.mockResolvedValue([])
    })

    const MASTER = {
      id: 42, note: 'affitto', raw_note: '', sign: '-', amount: 800, type_id: 1, user_id: 1, account_id: 7,
      year: 2026, month: 1, day: 1, date: '2026-01-01', withdrawal_ids: [], suppressed: [], realized: [],
    }

    it('pre-fills from the master and sends source_operation_id + repeat=0 on submit', async () => {
      mocks.route.query = { from_planned: '42', date: '2026-08-01' }
      mocks.opGet.mockResolvedValue(MASTER)
      const wrapper = await mountForm()
      await flushPromises()

      expect(mocks.opGet).toHaveBeenCalledWith('42')
      expect((wrapper.find('#op-date').element as HTMLInputElement).value).toBe('2026-08-01')
      expect((wrapper.find('#op-amount').element as HTMLInputElement).value).toBe('800')
      expect((wrapper.find('#op-sign').element as HTMLSelectElement).value).toBe('-')

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({
        source_operation_id: 42,
        date: '2026-08-01',
        amount: 800,
        type_id: 1,
        sign: '-',
        repeat: 0,
      }))
    })

    it('wires FormRepeater suppress/unsuppress to the service with the master id', async () => {
      mocks.route.query = { from_planned: '42', date: '2026-08-01' }
      mocks.opGet.mockResolvedValue(MASTER)
      mocks.opSuppress.mockResolvedValue({ operation_id: 42, suppressed: ['2026-08-01'] })
      mocks.opUnsuppress.mockResolvedValue({ operation_id: 42, suppressed: [] })
      const repeaterStub = {
        props: ['suppressed', 'realized'],
        emits: ['suppress', 'unsuppress'],
        template: `<div>
          <button class="stub-sup" @click="$emit('suppress', '2026-08-01')">s</button>
          <button class="stub-unsup" @click="$emit('unsuppress', '2026-08-01')">u</button>
        </div>`,
      }
      const wrapper = mount(OperationForm, { global: { stubs: { FormRepeater: repeaterStub, RouterLink: { template: '<a><slot /></a>' } } } })
      await flushPromises()

      await wrapper.find('.stub-sup').trigger('click')
      await flushPromises()
      expect(mocks.opSuppress).toHaveBeenCalledWith(42, '2026-08-01')

      await wrapper.find('.stub-unsup').trigger('click')
      await flushPromises()
      expect(mocks.opUnsuppress).toHaveBeenCalledWith(42, '2026-08-01')
    })

    it('sends repeat=0 on edit when the operation has no active rule (deactivates it server-side)', async () => {
      mocks.route.params = { id: '5' }
      mocks.opGet.mockResolvedValue({ ...MASTER, id: 5, repeat: 0 })
      const wrapper = await mountForm()
      await flushPromises()

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.opPut).toHaveBeenCalledWith('5', expect.objectContaining({ repeat: 0 }))
    })
  })
})
