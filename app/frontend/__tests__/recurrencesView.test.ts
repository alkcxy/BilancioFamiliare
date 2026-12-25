import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import RecurrencesView from '../views/RecurrencesView.vue'

const ROWS = vi.hoisted(() => [
  {
    id: 1, active: true, kind: 'operation',
    master: {
      id: 10, date: '2026-01-01', amount: 800, note: 'affitto', direction: 'cost',
      type: { id: 1, name: 'Affitto' },
      from_account: { id: 1, name: 'Conto UniCredit' }, to_account: null,
      user: { id: 1, name: 'User One' },
    },
    summary: 'ogni mese il giorno 1',
    next_occurrence: '2026-07-01',
    end_date: null,
    recurrence: {
      master_id: 10, master_date: '2026-01-01',
      siblings: [{ id: 20, date: '2026-06-01', amount: 800, sign: '-' }],
      planned: [
        { date: '2026-07-01', amount: 800, sign: '-' },
        { date: '2026-09-01', amount: 800, sign: '-' },
      ],
      suppressed: ['2026-08-01'],
    },
  },
  {
    id: 2, active: true, kind: 'transfer',
    master: {
      id: 11, date: '2026-01-15', amount: 200, note: 'giramento', direction: 'internal',
      type: null,
      from_account: { id: 1, name: 'Conto UniCredit' }, to_account: { id: 2, name: 'Contanti' },
      user: { id: 1, name: 'User One' },
    },
    summary: 'ogni settimana il venerdì',
    next_occurrence: '2026-06-19',
    end_date: '2026-12-31',
    recurrence: {
      master_id: 11, master_date: '2026-01-15',
      siblings: [],
      planned: [{ date: '2026-06-19', amount: 200, sign: null }],
      suppressed: [],
    },
  },
  {
    id: 3, active: false, kind: 'operation',
    master: {
      id: 12, date: '2025-01-01', amount: 50, note: 'vecchia regola', direction: 'cost',
      type: { id: 2, name: 'Bollette' },
      from_account: { id: 1, name: 'Conto UniCredit' }, to_account: null,
      user: { id: 1, name: 'User One' },
    },
    summary: 'ogni giorno',
    next_occurrence: null,
    end_date: null,
    recurrence: {
      master_id: 12, master_date: '2025-01-01',
      siblings: [],
      planned: [],
      suppressed: [],
    },
  },
])

const mocks = vi.hoisted(() => ({
  index: vi.fn(),
  deactivate: vi.fn(),
  opSuppress: vi.fn(),
  opUnsuppress: vi.fn(),
  trSuppress: vi.fn(),
  trUnsuppress: vi.fn(),
}))

vi.mock('../services/recurrenceService', () => ({
  recurrenceService: { index: mocks.index, deactivate: mocks.deactivate },
}))

vi.mock('../services/operationService', () => ({
  operationService: { suppress: mocks.opSuppress, unsuppress: mocks.opUnsuppress },
}))

vi.mock('../services/transferService', () => ({
  transferService: { suppress: mocks.trSuppress, unsuppress: mocks.trUnsuppress },
}))

const routerLinkStub = {
  props: ['to'],
  computed: {
    href(): string {
      return (this as unknown as { to: string }).to
    },
  },
  template: '<a :href="href"><slot /></a>',
}

function mountView() {
  return mount(RecurrencesView, { global: { stubs: { RouterLink: routerLinkStub } } })
}

async function expand(wrapper: ReturnType<typeof mountView>, ruleId: number) {
  await wrapper.find(`.recurrence-card[data-rule-id="${ruleId}"] .toggle-details`).trigger('click')
}

describe('RecurrencesView', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.index.mockResolvedValue(ROWS)
    mocks.deactivate.mockResolvedValue({})
    mocks.opSuppress.mockResolvedValue({ operation_id: 10, suppressed: ['2026-07-01', '2026-08-01'] })
    mocks.opUnsuppress.mockResolvedValue({ operation_id: 10, suppressed: [] })
    mocks.trSuppress.mockResolvedValue({ operation_id: 11, suppressed: ['2026-06-19'] })
    mocks.trUnsuppress.mockResolvedValue({ operation_id: 11, suppressed: [] })
  })

  it('lists the active rules with master data, summary, next occurrence and end date', async () => {
    const wrapper = mountView()
    await flushPromises()
    const text = wrapper.text()
    expect(text).toContain('Affitto')
    expect(text).toContain('ogni mese il giorno 1')
    expect(text).toContain('nessuna scadenza')
    expect(text).toContain('800,00')
    expect(text).toContain('Conto UniCredit')
    expect(text).toContain('ogni settimana il venerdì')
    expect(text).toContain('giramento')
    expect(wrapper.find('[data-next-occurrence="2026-07-01"]').exists()).toBe(true)
    expect(wrapper.find('[data-end-date="2026-12-31"]').exists()).toBe(true)
  })

  it('keeps the deactivated rules in a collapsed section', async () => {
    const wrapper = mountView()
    await flushPromises()
    expect(wrapper.text()).not.toContain('vecchia regola')
    await wrapper.find('.toggle-inactive').trigger('click')
    expect(wrapper.text()).toContain('vecchia regola')
    expect(wrapper.find('.inactive-section').text()).toContain('ogni giorno')
  })

  it('shows created, planned and removed dates with the same template as the movement detail', async () => {
    const wrapper = mountView()
    await flushPromises()
    await expand(wrapper, 1)
    const card = wrapper.find('.recurrence-card[data-rule-id="1"] .recurrence-group-card')
    expect(card.exists()).toBe(true)
    const text = card.text()
    expect(text).toContain('Ricorrenza')
    expect(text).toContain('Occorrenze create:')
    expect(text).toContain('Prossime occorrenze previste:')
    expect(text).toContain('Date rimosse:')
    // the created occurrence links to its detail page like in MovementShow
    const created = card.find('a[href="/operations/20"]')
    expect(created.exists()).toBe(true)
    expect(created.classes()).toContain('badge')
    expect(created.classes()).toContain('text-bg-success')
    // planned dates are plain badges, removed dates are struck through
    expect(card.text()).toContain('01/07/2026')
    expect(card.find('.text-decoration-line-through').exists()).toBe(true)
    expect(card.text()).toContain('01/08/2026')
    // no master link inside the card: the rule card already links the master
    expect(text).not.toContain('Creato da:')
  })

  it('excludes a planned date through the operations facade', async () => {
    const wrapper = mountView()
    await flushPromises()
    await expand(wrapper, 1)
    const button = wrapper.find('button.date-action[data-date="2026-07-01"]')
    expect(button.text()).toBe('🗑')
    expect(button.attributes('title')).toBe('Elimina questa occorrenza prevista')
    await button.trigger('click')
    await flushPromises()
    expect(mocks.opSuppress).toHaveBeenCalledWith(10, '2026-07-01')
    expect(mocks.trSuppress).not.toHaveBeenCalled()
    expect(mocks.index).toHaveBeenCalledTimes(2)
  })

  it('reincludes a removed date through unsuppress', async () => {
    const wrapper = mountView()
    await flushPromises()
    await expand(wrapper, 1)
    const button = wrapper.find('button.date-action[data-date="2026-08-01"]')
    expect(button.text()).toBe('↺')
    expect(button.attributes('title')).toBe('Reincludi questa occorrenza')
    await button.trigger('click')
    await flushPromises()
    expect(mocks.opUnsuppress).toHaveBeenCalledWith(10, '2026-08-01')
  })

  it('uses the transfers facade for transfer-kind rules', async () => {
    const wrapper = mountView()
    await flushPromises()
    await expand(wrapper, 2)
    await wrapper.find('button.date-action[data-date="2026-06-19"]').trigger('click')
    await flushPromises()
    expect(mocks.trSuppress).toHaveBeenCalledWith(11, '2026-06-19')
    expect(mocks.opSuppress).not.toHaveBeenCalled()
  })

  it('stops a rule only after confirmation and reloads the list', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    await card.find('.stop-rule').trigger('click')
    expect(mocks.deactivate).not.toHaveBeenCalled()
    expect(card.find('.confirm-stop').exists()).toBe(true)
    await card.find('.confirm-yes').trigger('click')
    await flushPromises()
    expect(mocks.deactivate).toHaveBeenCalledWith(1)
    expect(mocks.index).toHaveBeenCalledTimes(2)
  })

  it('shows an error when the index fails', async () => {
    mocks.index.mockRejectedValue(new Error('boom'))
    const wrapper = mountView()
    await flushPromises()
    expect(wrapper.text()).toContain('Impossibile caricare le ricorrenze')
  })

  it('shows an error when deactivate fails and clears it on the next success', async () => {
    mocks.deactivate.mockRejectedValueOnce(new Error('stop failed'))
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    await card.find('.stop-rule').trigger('click')
    await card.find('.confirm-yes').trigger('click')
    await flushPromises()
    expect(wrapper.text()).toContain('stop failed')

    await wrapper.find('.recurrence-card[data-rule-id="1"] .confirm-yes').trigger('click')
    await flushPromises()
    expect(mocks.deactivate).toHaveBeenCalledTimes(2)
    expect(wrapper.text()).not.toContain('stop failed')
  })

  it('shows an error when a date action fails', async () => {
    mocks.opSuppress.mockRejectedValueOnce(new Error('suppress failed'))
    const wrapper = mountView()
    await flushPromises()
    await expand(wrapper, 1)
    await wrapper.find('button.date-action[data-date="2026-07-01"]').trigger('click')
    await flushPromises()
    expect(wrapper.text()).toContain('suppress failed')
  })

  it('does not deactivate when the confirmation is cancelled', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    await card.find('.stop-rule').trigger('click')
    await card.find('.confirm-no').trigger('click')
    await flushPromises()
    expect(mocks.deactivate).not.toHaveBeenCalled()
    expect(wrapper.find('.recurrence-card[data-rule-id="1"] .confirm-stop').exists()).toBe(false)
  })

  it('shows an empty state when there are no active rules', async () => {
    mocks.index.mockResolvedValue([ROWS[2]])
    const wrapper = mountView()
    await flushPromises()
    expect(wrapper.text()).toContain('Nessuna ricorrenza attiva')
  })
})
