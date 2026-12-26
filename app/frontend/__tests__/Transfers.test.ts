import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { nextTick } from 'vue'
import { setActivePinia, createPinia } from 'pinia'
import TransfersList from '../views/transfers/TransfersList.vue'
import { LIVE_SEARCH_DEBOUNCE_MS } from '../composables/useLiveSearch'
import TransferForm from '../views/transfers/TransferForm.vue'
import AccountsList from '../views/accounts/AccountsList.vue'
import AccountMovements from '../views/accounts/AccountMovements.vue'

const TRANSFERS = [
  {
    id: 1, from_account_id: 1, to_account_id: 2, type_id: 6, adjustment: false, amount: 200, date: '2027-01-05',
    year: 2027, month: 1, day: 5, note: 'prelievo bancomat',
    type: { id: 6, name: 'Risparmio' },
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 2, name: 'Contanti', kind: 'cash' },
    user: { id: 1, name: 'User One' }, created_at: '', updated_at: '',
  },
  {
    id: 2, from_account_id: null, to_account_id: 1, adjustment: true, amount: 50, date: '2027-01-06',
    year: 2027, month: 1, day: 6, note: 'aggiustamento saldo reale',
    from_account: null,
    to_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    user: { id: 1, name: 'User One' }, created_at: '', updated_at: '',
  },
]

const ACCOUNTS = vi.hoisted(() => [
  { id: 1, name: 'Conto UniCredit', iban: 'IT60', kind: 'bank', allow_negative: false, opening_balance: 1000, opening_date: '2027-01-01', user_id: null, balance: 800, description: null, created_at: '', updated_at: '', url: '' },
  { id: 2, name: 'Contanti', iban: null, kind: 'cash', allow_negative: false, opening_balance: 0, opening_date: '2027-01-01', user_id: null, balance: 200, description: null, created_at: '', updated_at: '', url: '' },
])

const mocks = vi.hoisted(() => ({
  getPage: vi.fn(),
  destroy: vi.fn(),
  post: vi.fn().mockResolvedValue({ id: 9 }),
  put: vi.fn().mockResolvedValue({ id: 1 }),
  get: vi.fn(),
  suppress: vi.fn(),
  unsuppress: vi.fn(),
  realize: vi.fn(),
  getList: vi.fn().mockResolvedValue(ACCOUNTS),
  accGetPage: vi.fn(),
  accGet: vi.fn(),
  accMovements: vi.fn(),
  accBalance: vi.fn(),
  typeGetList: vi.fn(),
  limitStatus: vi.fn(),
  push: vi.fn(),
  route: { params: {} as Record<string, string>, query: {} as Record<string, string> },
}))

vi.mock('vue-router', async (importOriginal) => {
  const actual = await importOriginal<typeof import('vue-router')>()
  return {
    ...actual,
    useRouter: () => ({ push: mocks.push }),
    useRoute: () => mocks.route,
  }
})

vi.mock('../services/transferService', () => ({
  transferService: {
    getPage: mocks.getPage, destroy: mocks.destroy, post: mocks.post, put: mocks.put, get: mocks.get,
    suppress: mocks.suppress, unsuppress: mocks.unsuppress, realize: mocks.realize,
  },
}))

vi.mock('../services/accountService', () => ({
  accountService: {
    getPage: mocks.accGetPage,
    getList: mocks.getList,
    destroy: vi.fn(),
    summary: vi.fn().mockResolvedValue({ accounts: [], total_balance: 0, cash_balance: 0, totals_by_kind: { bank: 0, cash: 0, investment: 0 } }),
    get: mocks.accGet,
    movements: mocks.accMovements,
    balance: mocks.accBalance,
  },
}))

const CASA = { id: 3, name: 'Casa', description: null, master_type_id: null, master_type: null, created_at: '', updated_at: '', url: '' }
const TYPES = [
  { id: 1, name: 'Alimentari', description: null, master_type_id: 1, master_type: null, created_at: '', updated_at: '', url: '' },
  { id: 2, name: 'Investimenti', description: null, master_type_id: 2, master_type: null, spending_roof: 500, created_at: '', updated_at: '', url: '' },
  // parent type (has children): not selectable
  CASA,
  // child of Casa: selectable with the "Casa > Mutuo" label
  { id: 4, name: 'Mutuo', description: null, master_type_id: 3, master_type: CASA, created_at: '', updated_at: '', url: '' },
  // disabled: not selectable
  { id: 5, name: 'Vecchia', description: null, master_type_id: 5, disabled: true, master_type: null, created_at: '', updated_at: '', url: '' },
]

vi.mock('../services/typeService', () => ({
  typeService: { getList: mocks.typeGetList },
}))

vi.mock('../services/operationService', () => ({
  operationService: { spendingLimitStatus: mocks.limitStatus },
}))

const routerLinkStub = { template: '<a><slot /></a>' }

describe('TransfersList', () => {
  afterEach(() => {
    vi.useRealTimers()
  })

  beforeEach(() => {
    setActivePinia(createPinia())
    sessionStorage.clear()
    vi.clearAllMocks()
    mocks.getPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: TRANSFERS, page, per_page: 30, total: TRANSFERS.length }),
    )
  })

  it('lists transfers with from/to, amount and adjustment marker', async () => {
    const wrapper = mount(TransfersList, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    const text = wrapper.text()
    expect(text).toContain('Conto UniCredit')
    expect(text).toContain('Contanti')
    expect(text).toContain('prelievo bancomat')
    expect(text).toContain('200,00')
    // type and user columns like the operations list; the adjustment row has no type
    expect(text).toContain('Risparmio')
    expect(text).toContain('User One')
    expect(wrapper.findAll('thead th').map((th) => th.text())).toContain('Tipo')
    expect(wrapper.findAll('thead th').map((th) => th.text())).toContain('Utente')
    expect(wrapper.findAll('tbody tr')).toHaveLength(2)
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('to'))
    expect(hrefs).toContain('/transfers/1')
    expect(hrefs).toContain('/transfers/1/edit')
    // the detail button must look like the operations one: solid primary, not info
    const detail = wrapper.findAll('a').find((a) => a.attributes('to') === '/transfers/1')!
    expect(detail.classes()).toContain('btn-primary')
    expect(detail.classes()).not.toContain('btn-info')
  })

  it('searches live after 3 characters and restores the full list when cleared', async () => {
    vi.useFakeTimers()
    const wrapper = mount(TransfersList, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    const input = wrapper.find('input[type="search"]')
    await input.setValue('prelievo')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, 'prelievo')
    await input.setValue('')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, undefined)
    vi.useRealTimers()
  })

  it('restores the last search when the page is mounted again', async () => {
    vi.useFakeTimers()
    const first = mount(TransfersList, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    await first.find('input[type="search"]').setValue('prelievo')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    first.unmount()
    mocks.getPage.mockClear()
    const second = mount(TransfersList, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    expect((second.find('input[type="search"]').element as HTMLInputElement).value).toBe('prelievo')
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, 'prelievo')
    vi.useRealTimers()
  })

  it('resets to page 1 on a new search and keeps the filter on page change', async () => {
    vi.useFakeTimers()
    mocks.getPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: TRANSFERS, page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(TransfersList, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(2, undefined)
    await wrapper.find('input[type="search"]').setValue('prelievo')
    vi.advanceTimersByTime(LIVE_SEARCH_DEBOUNCE_MS)
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(1, 'prelievo')
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(2, 'prelievo')
    vi.useRealTimers()
  })
})

describe('TransferForm', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = {}
    mocks.post.mockResolvedValue({ id: 9 })
    mocks.accBalance.mockResolvedValue({ account_id: 1, as_of: '2027-01-05', balance: 800 })
    mocks.typeGetList.mockResolvedValue(TYPES)
    mocks.getList.mockResolvedValue(ACCOUNTS)
  })

  it('marks required fields with the red-asterisk class', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    for (const id of ['transfer-amount', 'transfer-date']) {
      expect(wrapper.find(`label[for="${id}"]`).classes()).toContain('required-star')
    }
    // the note is optional everywhere: no asterisk
    expect(wrapper.find('label[for="transfer-note"]').classes()).not.toContain('required-star')
    // from/to are required only when not an adjustment
    expect(wrapper.find('label[for="transfer-from"]').classes()).toContain('required-star')
    await wrapper.find('input#transfer-adjustment').setValue(true)
    expect(wrapper.find('label[for="transfer-from"]').exists()).toBe(false)
    expect(wrapper.find('label[for="transfer-adjust-account"]').classes()).toContain('required-star')
    expect(wrapper.find('label[for="transfer-amount"]').exists()).toBe(false)
    expect(wrapper.find('label[for="transfer-target-balance"]').classes()).toContain('required-star')
  })

  it('preselects from/to account from query params (linked from account detail)', async () => {
    mocks.route.query = { from: '1' }
    const w1 = mount(TransferForm)
    await flushPromises()
    expect((w1.find('select#transfer-from').element as HTMLSelectElement).value).toBe('1')

    mocks.route.query = { to: '2' }
    const w2 = mount(TransferForm)
    await flushPromises()
    expect((w2.find('select#transfer-to').element as HTMLSelectElement).value).toBe('2')

    mocks.route.query = {}
  })

  it('prefills the amount from the query params (the + button of a calendar group)', async () => {
    mocks.route.query = { from: '1', to: '2', amount: '150' }
    const wrapper = mount(TransferForm)
    await flushPromises()
    expect((wrapper.find('select#transfer-from').element as HTMLSelectElement).value).toBe('1')
    expect((wrapper.find('select#transfer-to').element as HTMLSelectElement).value).toBe('2')
    expect((wrapper.find('input#transfer-amount').element as HTMLInputElement).value).toBe('150')
    mocks.route.query = {}
  })

  it('shows the optional category select with the selectable types only', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    const label = wrapper.find('label[for="transfer-type"]')
    expect(label.exists()).toBe(true)
    expect(label.classes()).not.toContain('required-star')
    const select = wrapper.find('select#transfer-type')
    // "—" plus Alimentari, Investimenti, Casa > Mutuo: the parent Casa and
    // the disabled Vecchia are not selectable
    expect(select.findAll('option')).toHaveLength(4)
    expect(select.text()).toContain('Alimentari')
    expect(select.text()).toContain('Investimenti')
    expect(select.text()).toContain('Casa > Mutuo')
    expect(select.text()).not.toContain('Vecchia')
    // a one-side row with a category would be an operation: hidden for adjustments
    await wrapper.find('input#transfer-adjustment').setValue(true)
    expect(wrapper.find('select#transfer-type').exists()).toBe(false)
  })

  it('sends the selected category in the payload', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('2')
    await wrapper.find('input#transfer-amount').setValue('200')
    await wrapper.find('select#transfer-type').setValue('2')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledTimes(1)
    expect(mocks.post.mock.calls[0][0]).toMatchObject({ from_account_id: 1, to_account_id: 2, amount: 200, type_id: 2 })
  })

  it('prefills the category from the query params (the + button of a category group)', async () => {
    mocks.route.query = { from: '1', to: '2', type_id: '2', amount: '150' }
    const wrapper = mount(TransferForm)
    await flushPromises()
    expect((wrapper.find('select#transfer-type').element as HTMLSelectElement).value).toBe('2')
    mocks.route.query = {}
  })

  it('loads the category on edit', async () => {
    mocks.route.params = { id: '1' }
    mocks.get.mockResolvedValue({ ...TRANSFERS[0], type_id: 2 })
    const wrapper = mount(TransferForm)
    await flushPromises()
    expect((wrapper.find('select#transfer-type').element as HTMLSelectElement).value).toBe('2')
    mocks.route.params = {}
  })

  it('warns when a categorized versamento to an investment account exceeds the limit', async () => {
    vi.useFakeTimers()
    const broker = { id: 3, name: 'Moneyfarm', iban: null, kind: 'investment', allow_negative: false, opening_balance: 0, opening_date: '2027-01-01', user_id: null, balance: 0, description: null, created_at: '', updated_at: '', url: '' }
    mocks.getList.mockResolvedValue([...ACCOUNTS, broker])
    mocks.limitStatus.mockResolvedValue({ cap: 1, total_month: 450, avg_month: 300, limit: { amount: 400, from: '2027-01' }, roof: 500, direction: 'cost' })
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('3')
    await wrapper.find('input#transfer-amount').setValue('200')
    await wrapper.find('select#transfer-type').setValue('2')
    vi.advanceTimersByTime(700)
    await flushPromises()
    expect(mocks.limitStatus).toHaveBeenCalledWith(expect.objectContaining({ type_id: 2, sign: '-', amount: 200 }))
    expect(wrapper.text()).toContain('Tetto di spesa per Investimenti')
    expect(wrapper.text()).toContain('È stato superato il tetto di spesa mensile per questa categoria.')
    expect(wrapper.text()).toContain('450,00')
    expect(wrapper.find('.alert-danger').exists()).toBe(true)
    vi.useRealTimers()
  })

  it('does not show limit alerts for internal giroconti or without a category', async () => {
    vi.useFakeTimers()
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('2')
    await wrapper.find('input#transfer-amount').setValue('200')
    vi.advanceTimersByTime(700)
    await flushPromises()
    // no category selected yet
    expect(mocks.limitStatus).not.toHaveBeenCalled()
    // internal giroconto banca-contanti with a category: the backend answers
    // direction internal, so no limit alert is shown
    mocks.limitStatus.mockResolvedValue({ cap: null, total_month: 0, avg_month: 0, limit: null, roof: null, direction: 'internal' })
    await wrapper.find('select#transfer-type').setValue('2')
    vi.advanceTimersByTime(700)
    await flushPromises()
    expect(mocks.limitStatus).toHaveBeenCalledWith(expect.objectContaining({ from_account_id: 1, to_account_id: 2 }))
    expect(wrapper.find('.alert-danger').exists()).toBe(false)
    expect(wrapper.text()).not.toContain('Tetto di spesa')
    vi.useRealTimers()
  })

  it('rejects from == to', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('1')
    await wrapper.find('input#transfer-amount').setValue('10')
    await wrapper.find('input#transfer-note').setValue('nota')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).not.toHaveBeenCalled()
    expect(wrapper.text()).toContain('coincidono')
  })

  it('posts a normal transfer', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('2')
    await wrapper.find('input#transfer-amount').setValue('200')
    await wrapper.find('input#transfer-note').setValue('prelievo')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledTimes(1)
    expect(mocks.post.mock.calls[0][0]).toMatchObject({ from_account_id: 1, to_account_id: 2, amount: 200, note: 'prelievo' })
    expect(mocks.push).toHaveBeenCalledWith('/transfers')
  })

  it('posts a normal transfer without a note', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('2')
    await wrapper.find('input#transfer-amount').setValue('200')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledTimes(1)
    expect(mocks.post.mock.calls[0][0]).toMatchObject({ from_account_id: 1, to_account_id: 2, amount: 200, note: '' })
  })

  it('adjustment mode shows the target balance field instead of the amount, with the current balance', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await flushPromises()
    expect(wrapper.find('input#transfer-amount').exists()).toBe(false)
    const target = wrapper.find('input#transfer-target-balance')
    expect(target.exists()).toBe(true)
    expect(wrapper.find('label[for="transfer-target-balance"]').classes()).toContain('required-star')
    expect(mocks.accBalance).toHaveBeenCalledWith(1, expect.objectContaining({ as_of: expect.any(String) }))
    expect(wrapper.text()).toContain('800,00')
  })

  it('shows the live difference preview for the target balance', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await flushPromises()
    await wrapper.find('input#transfer-target-balance').setValue('950')
    await flushPromises()
    expect(wrapper.text()).toContain('150,00')
    expect(wrapper.text()).toContain('entra')
    await wrapper.find('input#transfer-target-balance').setValue('700')
    await flushPromises()
    expect(wrapper.text()).toContain('100,00')
    expect(wrapper.text()).toContain('esce')
  })

  it('posts an adjustment as account_id + target_balance, without amount/from/to', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await wrapper.find('input#transfer-target-balance').setValue('950')
    await wrapper.find('input#transfer-note').setValue('aggiustamento')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledTimes(1)
    const payload = mocks.post.mock.calls[0][0]
    expect(payload).toMatchObject({ account_id: 1, target_balance: 950, note: 'aggiustamento' })
    expect(payload).not.toHaveProperty('amount')
    expect(payload).not.toHaveProperty('from_account_id')
    expect(payload).not.toHaveProperty('to_account_id')
    expect(mocks.push).toHaveBeenCalledWith('/transfers')
  })

  it('posts an adjustment without a note', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await wrapper.find('input#transfer-target-balance').setValue('950')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledTimes(1)
    expect(mocks.post.mock.calls[0][0]).toMatchObject({ account_id: 1, target_balance: 950, note: '' })
  })

  it('rejects an adjustment whose target equals the current balance', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await wrapper.find('input#transfer-target-balance').setValue('800')
    await wrapper.find('input#transfer-note').setValue('aggiustamento')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).not.toHaveBeenCalled()
    expect(wrapper.text()).toContain('coincide')
  })

  it('survives a failing balance request without stale preview', async () => {
    mocks.accBalance.mockRejectedValue(new Error('rete giu'))
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await flushPromises()
    await wrapper.find('input#transfer-target-balance').setValue('950')
    await flushPromises()
    expect(wrapper.text()).not.toContain('entra nel conto')
    expect(wrapper.text()).not.toContain('esce dal conto')
  })

  it('in edit mode preloads the target balance from the balance including the adjustment', async () => {
    mocks.route.params = { id: '2' }
    mocks.get.mockResolvedValue(TRANSFERS[1])
    mocks.accBalance.mockResolvedValue({ account_id: 1, as_of: '2027-01-06', balance: 850 })
    const wrapper = mount(TransferForm)
    await flushPromises()
    expect((wrapper.find('input#transfer-adjustment').element as HTMLInputElement).checked).toBe(true)
    const target = wrapper.find('input#transfer-target-balance')
    expect(target.exists()).toBe(true)
    expect((target.element as HTMLInputElement).value).toBe('850')
    mocks.route.params = {}
  })

  it('sends repeat=0 on a plain transfer (no recurrence)', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('2')
    await wrapper.find('input#transfer-amount').setValue('200')
    await wrapper.find('input#transfer-note').setValue('prelievo')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledWith(expect.objectContaining({ repeat: 0 }))
  })

  it('shows the repeater and sends the repeat params on create', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('select#transfer-from').setValue('1')
    await wrapper.find('select#transfer-to').setValue('2')
    await wrapper.find('input#transfer-amount').setValue('200')
    await wrapper.find('input#transfer-date').setValue('2027-01-15')
    await wrapper.find('input#transfer-note').setValue('giramento')

    await wrapper.find('#rep-repeat').setValue(true)
    await wrapper.find('#rep-interval').setValue('1')
    await wrapper.find('#rep-type').setValue('3')
    await wrapper.find('#rep-last-date').setValue('2027-12-31')
    await wrapper.find('form').trigger('submit')
    await flushPromises()

    expect(mocks.post).toHaveBeenCalledWith(expect.objectContaining({
      repeat: 1,
      interval_repeat: 1,
      type_repeat: '3',
      day_of_month_repeat: '15',
      last_date_repeat: '2027-12-31',
    }))
  })

  it('hides the repeater for adjustments and sends repeat=0', async () => {
    const wrapper = mount(TransferForm)
    await flushPromises()
    await wrapper.find('input#transfer-adjustment').setValue(true)
    expect(wrapper.find('#rep-repeat').exists()).toBe(false)
    await wrapper.find('select#transfer-adjust-account').setValue('1')
    await wrapper.find('input#transfer-target-balance').setValue('950')
    await wrapper.find('input#transfer-note').setValue('aggiustamento')
    await wrapper.find('form').trigger('submit')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledWith(expect.objectContaining({ repeat: 0 }))
  })

  describe('recurrence date exclusion', () => {
    const repeaterStub = {
      props: ['suppressed', 'realized'],
      emits: ['suppress', 'unsuppress', 'update:repeat'],
      template: `<div>
        <button class="stub-rep" @click="$emit('update:repeat', 1)">rep</button>
        <button class="stub-sup" @click="$emit('suppress', '2027-02-15')">s</button>
        <button class="stub-unsup" @click="$emit('unsuppress', '2027-02-15')">u</button>
        <span class="stub-suppressed">{{ (suppressed || []).join(',') }}</span>
      </div>`,
    }

    async function mountWithStub() {
      const wrapper = mount(TransferForm, { global: { stubs: { FormRepeater: repeaterStub, RouterLink: routerLinkStub } } })
      await flushPromises()
      return wrapper
    }

    async function fillAndSubmit(wrapper: Awaited<ReturnType<typeof mountWithStub>>) {
      await wrapper.find('select#transfer-from').setValue('1')
      await wrapper.find('select#transfer-to').setValue('2')
      await wrapper.find('input#transfer-amount').setValue('200')
      await wrapper.find('input#transfer-date').setValue('2027-01-15')
      await wrapper.find('input#transfer-note').setValue('giramento')
      await wrapper.find('form').trigger('submit')
      await flushPromises()
    }

    it('keeps excluded dates local on create and sends them as suppressed_dates', async () => {
      const wrapper = await mountWithStub()

      await wrapper.find('.stub-rep').trigger('click')
      await wrapper.find('.stub-sup').trigger('click')
      await nextTick()

      expect(mocks.suppress).not.toHaveBeenCalled()
      expect(wrapper.find('.stub-suppressed').text()).toBe('2027-02-15')

      await fillAndSubmit(wrapper)
      expect(mocks.post).toHaveBeenCalledWith(expect.objectContaining({
        repeat: 1,
        suppressed_dates: ['2027-02-15'],
      }))
    })

    it('prefills the rule on edit and wires suppress/unsuppress to the service', async () => {
      mocks.route.params = { id: '5' }
      mocks.get.mockResolvedValue({
        id: 5, from_account_id: 1, to_account_id: 2, adjustment: false, amount: 200, date: '2027-01-15',
        year: 2027, month: 1, day: 15, note: 'giramento',
        from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
        to_account: { id: 2, name: 'Contanti', kind: 'cash' },
        user: { id: 1, name: 'User One' }, created_at: '', updated_at: '',
        repeat: 1, interval_repeat: 1, type_repeat: '3', week_repeat: '', wday_repeat: '',
        day_of_month_repeat: '15', last_date_repeat: '2027-12-31',
        suppressed: ['2027-03-15'], realized: [{ id: 8, date: '2027-02-15' }],
      })
      mocks.suppress.mockResolvedValue({ operation_id: 5, suppressed: ['2027-03-15', '2027-02-15'] })
      mocks.unsuppress.mockResolvedValue({ operation_id: 5, suppressed: ['2027-03-15'] })
      mocks.put.mockResolvedValue({ id: 5 })

      const wrapper = await mountWithStub()
      expect(mocks.get).toHaveBeenCalledWith('5')
      expect(wrapper.find('.stub-suppressed').text()).toBe('2027-03-15')

      await wrapper.find('.stub-sup').trigger('click')
      await flushPromises()
      expect(mocks.suppress).toHaveBeenCalledWith(5, '2027-02-15')

      await wrapper.find('.stub-unsup').trigger('click')
      await flushPromises()
      expect(mocks.unsuppress).toHaveBeenCalledWith(5, '2027-02-15')

      await wrapper.find('form').trigger('submit')
      await flushPromises()
      expect(mocks.put).toHaveBeenCalledWith('5', expect.objectContaining({
        repeat: 1,
        interval_repeat: 1,
        type_repeat: '3',
        day_of_month_repeat: '15',
        last_date_repeat: '2027-12-31',
      }))
      mocks.route.params = {}
    })
  })
})

describe('AccountMovements', () => {
  it('links operation rows to the operation detail and transfer rows to the transfer detail', async () => {
    mocks.route.params = { id: '1' }
    mocks.accGet.mockResolvedValue({ id: 1, name: 'Conto UniCredit', kind: 'bank', balance: 800 })
    mocks.accMovements.mockResolvedValue([
      { kind: 'operation', id: 42, date: '2027-01-05', amount: -30, sign: '-', note: 'spesa', type_name: 'Alimentari' },
      { kind: 'transfer', id: 7, date: '2027-01-06', amount: 100, sign: '+', note: 'da banca' },
      { kind: 'adjustment', id: 9, date: '2027-01-07', amount: 5, sign: '+', note: 'interessi' },
    ])
    const wrapper = mount(AccountMovements, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(3)
    const link = rows[0].find('a')
    expect(link.exists()).toBe(true)
    expect(link.attributes('to')).toBe('/operations/42')
    expect(link.text()).toContain('Alimentari')
    expect(rows[1].find('a').attributes('to')).toBe('/transfers/7')
    expect(rows[1].find('a').text()).toContain('Trasferimento')
    expect(rows[2].find('a').attributes('to')).toBe('/transfers/9')
    expect(rows[2].find('a').text()).toContain('Aggiustamento')
    mocks.route.params = {}
  })

  it('offers transfer buttons preselected on this account', async () => {
    mocks.route.params = { id: '1' }
    mocks.accGet.mockResolvedValue({ id: 1, name: 'Conto UniCredit', kind: 'bank', balance: 800 })
    mocks.accMovements.mockResolvedValue([])
    const wrapper = mount(AccountMovements, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    const tos = wrapper.findAll('a').map(a => a.attributes('to'))
    expect(tos).toContain('/transfers/new?from=1')
    expect(tos).toContain('/transfers/new?to=1')
    mocks.route.params = {}
  })
})

describe('AccountsList balance column', () => {
  it('shows the per-account balance', async () => {
    mocks.accGetPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: ACCOUNTS, page, per_page: 30, total: ACCOUNTS.length }),
    )
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: routerLinkStub } } })
    await flushPromises()
    const text = wrapper.text()
    expect(text).toContain('Saldo')
    expect(text).toContain('800,00')
    expect(text).toContain('200,00')
  })
})
