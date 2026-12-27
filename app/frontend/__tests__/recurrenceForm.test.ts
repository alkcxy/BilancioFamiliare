import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import RecurrenceFormView from '../views/RecurrenceFormView.vue'

const ROW = {
  id: 1, active: true, kind: 'operation',
  master: {
    id: 10, date: '2026-01-01', amount: 800, note: 'affitto', direction: 'cost',
    type: { id: 1, name: 'Affitto' },
    from_account: { id: 1, name: 'Conto' }, to_account: null,
    user: { id: 1, name: 'User One' },
  },
  summary: 'ogni mese il giorno 1',
  amount_override: null,
  effective_amount: 800,
  next_occurrence: '2026-07-01',
  end_date: null,
  suppressed: ['2026-03-01'],
  planned: [{ date: '2026-07-01', suppressed: false }],
  recurrence: {
    master_id: 10, master_date: '2026-01-01',
    siblings: [{ id: 99, date: '2026-02-01', amount: 800, sign: '-' }],
    planned: [{ date: '2026-07-01', amount: 800, sign: '-' }],
    suppressed: ['2026-03-01'],
  },
}

const MASTER_OP = {
  id: 10, date: '2026-01-01', year: 2026, month: 1, day: 1,
  note: 'affitto', amount: 800, sign: '-', direction: 'cost',
  type_id: 1, user_id: 1, account_id: 1,
  type: { id: 1, name: 'Affitto' }, user: { id: 1, name: 'User One' },
  repeat: 1, interval_repeat: 1, type_repeat: '3', week_repeat: '', wday_repeat: '',
  day_of_month_repeat: '1', last_date_repeat: '',
  suppressed: ['2026-03-01'], realized: [{ id: 99, date: '2026-02-01' }],
}

const mocks = vi.hoisted(() => ({
  index: vi.fn(),
  update: vi.fn(),
  opGet: vi.fn(),
  opSuppress: vi.fn(),
  opUnsuppress: vi.fn(),
  trGet: vi.fn(),
  push: vi.fn(),
  route: { params: { id: '1' } as Record<string, string> },
}))

vi.mock('vue-router', async (importOriginal) => {
  const actual = await importOriginal<typeof import('vue-router')>()
  return {
    ...actual,
    useRouter: () => ({ push: mocks.push }),
    useRoute: () => mocks.route,
  }
})

vi.mock('../services/recurrenceService', () => ({
  recurrenceService: { index: mocks.index, update: mocks.update },
}))

vi.mock('../services/operationService', () => ({
  operationService: { get: mocks.opGet, suppress: mocks.opSuppress, unsuppress: mocks.opUnsuppress },
}))

vi.mock('../services/transferService', () => ({
  transferService: { get: mocks.trGet, suppress: vi.fn(), unsuppress: vi.fn() },
}))

const routerLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

function mountView() {
  return mount(RecurrenceFormView, { global: { stubs: { RouterLink: routerLinkStub } } })
}

describe('RecurrenceFormView', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.index.mockResolvedValue([ROW])
    mocks.update.mockResolvedValue(ROW)
    mocks.opGet.mockResolvedValue(MASTER_OP)
    mocks.opSuppress.mockResolvedValue({ operation_id: 10, suppressed: ['2026-03-01', '2026-04-01'] })
    mocks.opUnsuppress.mockResolvedValue({ operation_id: 10, suppressed: [] })
  })

  it('pre-fills the repeater from the master detail and links the master', async () => {
    const wrapper = mountView()
    await flushPromises()
    expect((wrapper.find('#rep-repeat').element as HTMLInputElement).checked).toBe(true)
    expect((wrapper.find('#rep-interval').element as HTMLInputElement).value).toBe('1')
    expect((wrapper.find('#rep-type').element as HTMLSelectElement).value).toBe('3')
    expect((wrapper.find('#rep-dom').element as HTMLInputElement).value).toBe('1')
    expect(wrapper.findAll('a').map((l) => l.attributes('href'))).toContain('/operations/10')
    expect(wrapper.text()).toContain('1 data esclusa:')
  })

  it('saves the mapped params and navigates back to the list', async () => {
    const wrapper = mountView()
    await flushPromises()
    await wrapper.find('#rep-interval').setValue(2)
    await wrapper.find('.save-button').trigger('click')
    await flushPromises()
    expect(mocks.update).toHaveBeenCalledWith(1, {
      repeat: 1, interval: 2, type: '3', week: '', wday: '', day_of_month: '1', last_date: '', amount: '',
    })
    expect(mocks.push).toHaveBeenCalledWith('/recurrences')
  })

  it('pre-fills the future amount from the rule override, empty without one', async () => {
    const wrapper = mountView()
    await flushPromises()
    const input = wrapper.find('#recurrence-amount')
    expect(input.exists()).toBe(true)
    expect((input.element as HTMLInputElement).value).toBe('')

    mocks.index.mockResolvedValue([{ ...ROW, amount_override: 12.5, effective_amount: 12.5 }])
    const withOverride = mountView()
    await flushPromises()
    expect((withOverride.find('#recurrence-amount').element as HTMLInputElement).value).toBe('12.5')
  })

  it('saves the future amount override and clears it when emptied', async () => {
    const wrapper = mountView()
    await flushPromises()
    await wrapper.find('#recurrence-amount').setValue('12.50')
    await wrapper.find('.save-button').trigger('click')
    await flushPromises()
    expect(mocks.update).toHaveBeenCalledWith(1, expect.objectContaining({ amount: 12.5 }))

    mocks.index.mockResolvedValue([{ ...ROW, amount_override: 12.5, effective_amount: 12.5 }])
    mocks.update.mockClear()
    const withOverride = mountView()
    await flushPromises()
    await withOverride.find('#recurrence-amount').setValue('')
    await withOverride.find('.save-button').trigger('click')
    await flushPromises()
    expect(mocks.update).toHaveBeenCalledWith(1, expect.objectContaining({ amount: '' }))
  })

  it('sends repeat=0 when the repeat checkbox is unchecked', async () => {
    const wrapper = mountView()
    await flushPromises()
    await wrapper.find('#rep-repeat').setValue(false)
    await wrapper.find('.save-button').trigger('click')
    await flushPromises()
    expect(mocks.update).toHaveBeenCalledWith(1, expect.objectContaining({ repeat: 0 }))
    expect(mocks.push).toHaveBeenCalledWith('/recurrences')
  })

  it('calls the facade suppress when excluding a date from the preview', async () => {
    const wrapper = mountView()
    await flushPromises()
    await wrapper.find('span.badge.text-bg-secondary button.btn-close').trigger('click')
    await flushPromises()
    expect(mocks.opSuppress).toHaveBeenCalledWith(10, expect.stringMatching(/^\d{4}-\d{2}-\d{2}$/))
    expect(wrapper.text()).toContain('2 date escluse:')
  })

  it('shows an error when the rule is not in the index', async () => {
    mocks.index.mockResolvedValue([])
    const wrapper = mountView()
    await flushPromises()
    expect(wrapper.text()).toContain('Impossibile caricare la ricorrenza')
  })

  it('shows an error when the save fails and does not navigate', async () => {
    mocks.update.mockRejectedValue(new Error('intervallo non valido'))
    const wrapper = mountView()
    await flushPromises()
    await wrapper.find('.save-button').trigger('click')
    await flushPromises()
    expect(wrapper.text()).toContain('intervallo non valido')
    expect(mocks.push).not.toHaveBeenCalled()
  })
})
