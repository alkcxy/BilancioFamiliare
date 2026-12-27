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
    amount_override: 12.5,
    effective_amount: 12.5,
    next_occurrence: '2026-07-01',
    end_date: null,
    suppressed: ['2026-08-01'],
    planned: [
      { date: '2026-07-01', suppressed: false },
      { date: '2026-08-01', suppressed: true },
    ],
    recurrence: {
      master_id: 10,
      master_date: '2026-01-01',
      siblings: [{ id: 99, date: '2026-06-01', amount: 800, sign: '-' }],
      planned: [{ date: '2026-07-01', amount: 800, sign: '-' }],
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
    amount_override: null,
    effective_amount: 200,
    next_occurrence: '2026-06-19',
    end_date: '2026-12-31',
    suppressed: [],
    planned: [{ date: '2026-06-19', suppressed: false }],
    recurrence: {
      master_id: 11,
      master_date: '2026-01-15',
      siblings: [{ id: 77, date: '2026-05-15', amount: 200, sign: null }],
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
    amount_override: null,
    effective_amount: 50,
    next_occurrence: null,
    end_date: null,
    suppressed: [],
    planned: [],
    recurrence: null,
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

const routerLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

function mountView() {
  return mount(RecurrencesView, { global: { stubs: { RouterLink: routerLinkStub } } })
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

  it('excludes a planned date from the preview through the operations facade', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    expect(card.text()).toContain('Anteprima date')
    const badges = card.findAll('span.badge.text-bg-secondary')
    expect(badges).toHaveLength(1)
    await badges[0].find('button.btn-close').trigger('click')
    await flushPromises()
    expect(mocks.opSuppress).toHaveBeenCalledWith(10, '2026-07-01')
    expect(mocks.trSuppress).not.toHaveBeenCalled()
    expect(mocks.index).toHaveBeenCalledTimes(2)
  })

  it('reincludes an excluded date from the preview through unsuppress', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    expect(card.text()).toContain('1 data esclusa:')
    const removed = card.find('span.badge.text-bg-light.text-decoration-line-through')
    expect(removed.exists()).toBe(true)
    await removed.find('button').trigger('click')
    await flushPromises()
    expect(mocks.opUnsuppress).toHaveBeenCalledWith(10, '2026-08-01')
  })

  it('uses the transfers facade for transfer-kind rules', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="2"]')
    await card.find('span.badge.text-bg-secondary button.btn-close').trigger('click')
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
    await wrapper.find('.recurrence-card[data-rule-id="1"] span.badge.text-bg-secondary button.btn-close').trigger('click')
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

  it('shows the date preview like the operation form: planned badges, created links, excluded dates', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    expect(card.text()).toContain('Anteprima date')
    expect(card.text()).toContain('Operazioni già create:')
    expect(card.text()).toContain('1 data esclusa:')
    expect(card.findAll('a').map((l) => l.attributes('href'))).toContain('/operations/99')
  })

  it('uses the transfers labels and links for transfer-kind rules and no preview for inactive rules', async () => {
    const wrapper = mountView()
    await flushPromises()
    const transferCard = wrapper.find('.recurrence-card[data-rule-id="2"]')
    expect(transferCard.text()).toContain('Trasferimenti già creati:')
    expect(transferCard.findAll('a').map((l) => l.attributes('href'))).toContain('/transfers/77')

    await wrapper.find('.toggle-inactive').trigger('click')
    const inactive = wrapper.find('.inactive-section')
    expect(inactive.text()).not.toContain('Anteprima date')
  })

  it('shows the category as linked title with the note below, and the note as title when no category', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    const title = card.find('h2 a')
    expect(title.text()).toBe('Affitto')
    expect(title.attributes('href')).toBe('/operations/10')
    expect(card.find('h2 + div').text()).toBe('affitto')

    const transferCard = wrapper.find('.recurrence-card[data-rule-id="2"]')
    const transferTitle = transferCard.find('h2 a')
    expect(transferTitle.text()).toBe('giramento')
    expect(transferTitle.attributes('href')).toBe('/transfers/11')
  })

  it('links each rule card and inactive row to its edit page', async () => {
    const wrapper = mountView()
    await flushPromises()
    const card = wrapper.find('.recurrence-card[data-rule-id="1"]')
    expect(card.findAll('a').map((l) => l.attributes('href'))).toContain('/recurrences/1/edit')

    await wrapper.find('.toggle-inactive').trigger('click')
    const inactive = wrapper.find('.inactive-section')
    expect(inactive.findAll('a').map((l) => l.attributes('href'))).toContain('/recurrences/3/edit')
  })

  it('shows the category as title in the stopped section, with the note after when not empty', async () => {
    const wrapper = mountView()
    await flushPromises()
    await wrapper.find('.toggle-inactive').trigger('click')
    const row = wrapper.find('.inactive-section .recurrence-card[data-rule-id="3"]')
    const title = row.find('a')
    expect(title.text()).toBe('Bollette')
    expect(title.attributes('href')).toBe('/operations/12')
    expect(row.text()).toContain('vecchia regola')
  })

  it('shows the effective amount with the master amount when an override is set', async () => {
    const wrapper = mountView()
    await flushPromises()
    const overridden = wrapper.find('.recurrence-card[data-rule-id="1"]')
    expect(overridden.text()).toContain('12,50')
    expect(overridden.text()).toContain('800,00')

    const plain = wrapper.find('.recurrence-card[data-rule-id="2"]')
    expect(plain.text()).toContain('200,00')
    expect(plain.text()).not.toContain('prossime occorrenze')
  })
})
