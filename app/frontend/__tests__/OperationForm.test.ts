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

const ACCOUNTS = [
  { id: 7, name: 'Conto UniCredit', kind: 'bank', opening_date: '2020-01-01', created_at: '', updated_at: '', url: '' },
  { id: 8, name: 'Carta Revolut', kind: 'bank', opening_date: '2026-01-01', created_at: '', updated_at: '', url: '' },
  { id: 9, name: 'Cassa contanti', kind: 'cash', opening_date: '2026-06-01', created_at: '', updated_at: '', url: '' },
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
      await wrapper.find('#op-date').setValue('2027-01-01')
      await nextTick()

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

    it('only lists accounts already open at the operation date', async () => {
      const wrapper = await mountForm()
      await wrapper.find('#op-date').setValue('2025-06-01')
      await nextTick()
      let options = wrapper.find('#op-account').findAll('option')
      expect(options.map((o) => o.text())).toEqual(['Nessuno', 'Conto UniCredit'])

      await wrapper.find('#op-date').setValue('2026-03-01')
      await nextTick()
      options = wrapper.find('#op-account').findAll('option')
      expect(options.map((o) => o.text())).toEqual(['Nessuno', 'Conto UniCredit', 'Carta Revolut'])

      // the selected account stays listed when the date moves before its opening
      await wrapper.find('#op-date').setValue('2027-01-01')
      await nextTick()
      await wrapper.find('#op-account').setValue('9')
      await wrapper.find('#op-date').setValue('2025-01-01')
      await nextTick()
      options = wrapper.find('#op-account').findAll('option')
      expect(options.map((o) => o.text())).toContain('Cassa contanti')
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

  describe('no withdrawal workflow', () => {
    it('has no withdrawal picker and sends no withdrawal_ids, even on a cash account', async () => {
      const wrapper = await mountForm()
      expect(wrapper.find('#op-withdrawals').exists()).toBe(false)
      expect(wrapper.find('#op-income-withdrawal').exists()).toBe(false)

      await wrapper.find('#op-type').setValue('Alimentari')
      await nextTick()
      await wrapper.find('#op-sign').setValue('-')
      await wrapper.find('#op-amount').setValue(20)
      await wrapper.find('#op-account').setValue('9') // cash account
      await wrapper.find('form').trigger('submit')
      await flushPromises()

      expect(mocks.opPost).toHaveBeenCalledWith(expect.objectContaining({ sign: '-', account_id: 9 }))
      expect(mocks.opPost.mock.calls[0][0]).not.toHaveProperty('withdrawal_ids')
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
      mocks.apiPost.mockResolvedValue([])
    })

    const MASTER = {
      id: 42, note: 'affitto', raw_note: '', sign: '-', amount: 800, type_id: 1, user_id: 1, account_id: 7,
      year: 2026, month: 1, day: 1, date: '2026-01-01', suppressed: [], realized: [],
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

describe('create mode: esclusione date dalla ricorrenza', () => {
  beforeEach(() => {
    mocks.route.params = {}
    mocks.route.query = {}
  })

  const repeaterStub = {
    props: ['suppressed'],
    emits: ['suppress', 'unsuppress', 'update:repeat'],
    template: `<div>
      <button class="stub-rep" @click="$emit('update:repeat', 1)">rep</button>
      <button class="stub-sup" @click="$emit('suppress', '2027-02-15')">s</button>
      <button class="stub-unsup" @click="$emit('unsuppress', '2027-02-15')">u</button>
      <span class="stub-suppressed">{{ (suppressed || []).join(',') }}</span>
    </div>`,
  }

  async function mountCreateForm() {
    const wrapper = mount(OperationForm, {
      global: { stubs: { FormRepeater: repeaterStub, RouterLink: { template: '<a><slot /></a>' } } },
    })
    await flushPromises()
    return wrapper
  }

  async function fillAndSubmit(wrapper: Awaited<ReturnType<typeof mountCreateForm>>) {
    await wrapper.find('#op-date').setValue('2027-01-15')
    await wrapper.find('#op-type').setValue('Alimentari')
    await wrapper.find('#op-sign').setValue('-')
    await wrapper.find('#op-amount').setValue('20')
    await wrapper.find('#op-account').setValue('7')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
  }

  it('tiene le date escluse in locale, senza chiamare l endpoint, e le invia come suppressed_dates', async () => {
    const wrapper = await mountCreateForm()

    await wrapper.find('.stub-rep').trigger('click')
    await wrapper.find('.stub-sup').trigger('click')
    await nextTick()

    expect(mocks.opSuppress).not.toHaveBeenCalled()
    expect(wrapper.find('.stub-suppressed').text()).toBe('2027-02-15')

    await fillAndSubmit(wrapper)

    expect(mocks.opPost).toHaveBeenCalledWith(
      expect.objectContaining({ repeat: 1, suppressed_dates: ['2027-02-15'] }),
    )
  })

  it('ripristinare una data esclusa in creazione la toglie dalla lista locale', async () => {
    const wrapper = await mountCreateForm()

    await wrapper.find('.stub-rep').trigger('click')
    await wrapper.find('.stub-sup').trigger('click')
    await wrapper.find('.stub-unsup').trigger('click')
    await nextTick()

    expect(mocks.opUnsuppress).not.toHaveBeenCalled()
    expect(wrapper.find('.stub-suppressed').text()).toBe('')

    await fillAndSubmit(wrapper)

    expect(mocks.opPost).toHaveBeenCalledWith(
      expect.objectContaining({ repeat: 1, suppressed_dates: [] }),
    )
  })
})
