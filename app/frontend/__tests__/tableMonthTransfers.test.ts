import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import TableMonth from '../views/operations/TableMonth.vue'
import { op } from './fixtures/operation'
import type { CalendarTransfer } from '../types'

const RouterLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

const OPERATIONS = [
  op({ id: 1, sign: '-', amount: 30, day: 5, note: 'spesa', account_id: 1, account: { id: 1, name: 'Conto UniCredit', iban: '', cash: false } }),
  op({ id: 2, sign: '+', amount: 1000, day: 1, type_id: 2, type: { id: 2, name: 'Stipendio' }, account_id: 1, account: { id: 1, name: 'Conto UniCredit', iban: '', cash: false } }),
]

const TRANSFERS: CalendarTransfer[] = [
  {
    id: 7, date: '2026-03-10', year: 2026, month: 3, day: 10, amount: 100, note: 'prelievo', adjustment: false,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 2, name: 'Contanti', kind: 'cash' },
    user: { id: 1, name: 'Tester' },
  },
  {
    id: null, date: '2026-03-15', year: 2026, month: 3, day: 15, amount: 200, note: 'versamento', adjustment: false,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 3, name: 'Moneyfarm', kind: 'investment' },
    user: { id: 1, name: 'Tester' },
    type: { id: 5, name: 'Investimenti' },
    planned: true, master_id: 42,
  },
]

function mountTable(transfers: CalendarTransfer[] = TRANSFERS) {
  return mount(TableMonth, {
    props: { operations: OPERATIONS, transfers },
    global: { stubs: { RouterLink: RouterLinkStub } },
  })
}

// rows are located by visible cell text: notes stay hidden behind the popup,
// section headers and totals are th rows and are skipped by looking for td cells
function rowWith(wrapper: ReturnType<typeof mountTable>, text: string) {
  const row = wrapper.findAll('tbody tr').find((r) => r.findAll('td').length > 0 && r.text().includes(text))
  if (!row) throw new Error(`riga con "${text}" non trovata`)
  return row
}

describe('TableMonth fusa con i trasferimenti', () => {
  it('has the agreed columns: Tipo, Subtotale, Giorno, Utente, Conto in uscita, Conto in entrata, Importo, Note', () => {
    const wrapper = mountTable()
    const headers = wrapper.findAll('thead th').map((th) => th.text())
    expect(headers).toEqual(['Tipo', 'Subtotale', 'Giorno', 'Utente', 'Conto in uscita', 'Conto in entrata', 'Importo', 'Note', ''])
  })

  it('puts operation accounts in the outgoing or incoming column by sign', () => {
    const wrapper = mountTable()
    // first row of each operation group carries the Tipo/Subtotale rowspans:
    // cells are Tipo, Subtotale, Giorno, Utente, ContoU, ContoE, Importo, Note, actions
    const spesa = rowWith(wrapper, 'Alimentari').findAll('td')
    expect(spesa[4].text()).toBe('Conto UniCredit')
    expect(spesa[5].text()).toBe('')

    const stipendio = rowWith(wrapper, 'Stipendio').findAll('td')
    expect(stipendio[4].text()).toBe('')
    expect(stipendio[5].text()).toBe('Conto UniCredit')
  })

  it('renders the transfers section with both accounts, grouped by type label with subtotals', () => {
    const wrapper = mountTable()
    const text = wrapper.text()
    expect(text).toContain('Trasferimenti')
    expect(text).toContain('Investimenti')
    expect(text).toContain('Moneyfarm')
    expect(text).toContain('Contanti')
    expect(text).toContain('Totale Trasferimenti')

    // first row of the Trasferimenti group: Tipo, Subtotale, Giorno, Utente, ContoU, ContoE, ...
    const prelievo = rowWith(wrapper, 'Contanti').findAll('td')
    expect(prelievo[2].text()).toBe('10')
    expect(prelievo[3].text()).toBe('Tester')
    expect(prelievo[4].text()).toBe('Conto UniCredit')
    expect(prelievo[5].text()).toBe('Contanti')
  })

  it('marks planned transfers like planned operations: prevista badge near the buttons, no badge near the day', () => {
    const wrapper = mountTable()
    const planned = rowWith(wrapper, 'Moneyfarm')
    expect(planned.classes()).toContain('table-secondary')
    expect(planned.text()).toContain('prevista')
    const dayCell = planned.findAll('td')[2]
    expect(dayCell.text()).toBe('15')
    expect(dayCell.text()).not.toContain('prevista')
  })

  it('emits transfer events with the right payloads', async () => {
    const wrapper = mountTable()
    const prelievo = rowWith(wrapper, 'Contanti')
    const planned = rowWith(wrapper, 'Moneyfarm')

    await prelievo.find('button[title="Elimina il trasferimento"]').trigger('click')
    expect(wrapper.emitted('destroy-transfer')).toEqual([[7]])

    await planned.find('button[title="Conferma come trasferimento reale"]').trigger('click')
    expect(wrapper.emitted('realize-transfer')).toEqual([[{ id: 42, date: '2026-03-15' }]])

    await planned.find('button[title="Elimina questa occorrenza prevista"]').trigger('click')
    expect(wrapper.emitted('suppress-transfer')).toEqual([[{ id: 42, date: '2026-03-15' }]])
  })

  it('shows the note popup for realized transfers with a note', async () => {
    const wrapper = mountTable()
    const prelievo = rowWith(wrapper, 'Contanti')
    const noteButton = prelievo.findAll('button').find((b) => b.text() === 'Note')!
    expect(noteButton.exists()).toBe(true)
    await noteButton.trigger('click')
    expect(wrapper.find('.card.shadow').text()).toContain('prelievo')
  })

  it('renders no transfers section when the list is empty', () => {
    const wrapper = mountTable([])
    expect(wrapper.text()).not.toContain('Totale Trasferimenti')
  })

  it('has a + button on each transfer group that prefills a similar transfer', () => {
    const wrapper = mountTable()
    const links = wrapper.findAll('a').map((a) => a.attributes('href'))
    const plus = links.filter((h) => h?.startsWith('/transfers/new?'))
    expect(plus.length).toBe(2)
    expect(plus).toContain('/transfers/new?from=1&to=2&amount=100')
    expect(plus).toContain('/transfers/new?from=1&to=3&amount=200')
  })

  it('sums subtotals numerically even if amounts arrive as strings', () => {
    // regression: BigDecimal used to serialize as a string and the reduce
    // concatenated them ("0100200") instead of adding
    const stringAmounts = TRANSFERS.map((t) => ({ ...t, amount: String(t.amount) as unknown as number }))
    const wrapper = mountTable(stringAmounts)
    const text = wrapper.text()
    expect(text).toContain('300,00')
    expect(text).not.toContain('0100200')
  })
})
