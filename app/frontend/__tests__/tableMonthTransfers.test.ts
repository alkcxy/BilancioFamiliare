import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import TableMonth from '../views/operations/TableMonth.vue'
import { op } from './fixtures/operation'
import type { CalendarTransfer } from '../types'

const RouterLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

const OPERATIONS = [
  op({ id: 2, sign: '+', amount: 1000, day: 1, type_id: 2, type: { id: 2, name: 'Stipendio' }, account_id: 1, account: { id: 1, name: 'Conto UniCredit', iban: '', cash: false } }),
  op({ id: 1, sign: '-', amount: 30, day: 5, note: 'spesa', account_id: 1, account: { id: 1, name: 'Conto UniCredit', iban: '', cash: false } }),
  op({ id: 3, sign: '-', amount: 20, day: 5, type_id: 1, account_id: 1, account: { id: 1, name: 'Conto UniCredit', iban: '', cash: false } }),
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

function mountTable(transfers: CalendarTransfer[] = TRANSFERS, operations = OPERATIONS) {
  return mount(TableMonth, {
    props: { operations, transfers },
    global: { stubs: { RouterLink: RouterLinkStub } },
  })
}

// data rows only (section headers and totals are th rows)
function dataRows(wrapper: ReturnType<typeof mountTable>) {
  return wrapper.findAll('tbody tr').filter((r) => r.findAll('td').length > 0)
}

function rowWith(wrapper: ReturnType<typeof mountTable>, ...texts: string[]) {
  const row = dataRows(wrapper).find((r) => texts.every((t) => r.text().includes(t)))
  if (!row) throw new Error(`riga con "${texts.join('", "')}" non trovata`)
  return row
}

describe('TableMonth elenco unico per giorno', () => {
  it('has the agreed columns', () => {
    const wrapper = mountTable()
    const headers = wrapper.findAll('thead th').map((th) => th.text())
    expect(headers).toEqual(['Tipo', 'Subtotale', 'Giorno', 'Utente', 'Conto in uscita', 'Conto in entrata', 'Importo', 'Note', ''])
  })

  it('interleaves operations and transfers sorted by day', () => {
    const wrapper = mountTable()
    const labels = dataRows(wrapper).map((r) => {
      const text = r.text()
      if (text.includes('Stipendio')) return 'stipendio'
      if (text.includes('Moneyfarm')) return 'versamento'
      if (text.includes('Contanti')) return 'prelievo'
      return 'spesa'
    })
    expect(labels).toEqual(['stipendio', 'spesa', 'spesa', 'prelievo', 'versamento'])
  })

  it('puts operation accounts in the outgoing or incoming column by sign', () => {
    const wrapper = mountTable()
    // day-first rows carry Tipo, Subtotale, Giorno before the other cells
    const spesa = rowWith(wrapper, 'Alimentari', '30,00').findAll('td')
    expect(spesa[4].text()).toBe('Conto UniCredit')
    expect(spesa[5].text()).toBe('')

    const stipendio = rowWith(wrapper, 'Stipendio').findAll('td')
    expect(stipendio[4].text()).toBe('')
    expect(stipendio[5].text()).toBe('Conto UniCredit')
  })

  it('shows the category month total on each row, with no visual grouping', () => {
    const wrapper = mountTable()
    // both Alimentari debit rows show the same category total and their own day
    const rows = dataRows(wrapper).filter((r) => r.text().includes('Alimentari'))
    expect(rows).toHaveLength(2)
    for (const row of rows) {
      const cells = row.findAll('td')
      expect(cells[1].text()).toContain('50,00')
      expect(cells[2].text()).toBe('5')
    }
    // the salary row shows its own category total
    const stipendio = rowWith(wrapper, 'Stipendio').findAll('td')
    expect(stipendio[1].text()).toContain('1000,00')
    expect(stipendio[2].text()).toBe('1')
    // a transfer without category gets no subtotal
    const prelievo = rowWith(wrapper, 'Contanti').findAll('td')
    expect(prelievo[1].text()).toBe('—')
    expect(prelievo[2].text()).toBe('10')
    expect(prelievo[3].text()).toBe('Tester')
    expect(prelievo[4].text()).toBe('Conto UniCredit')
    expect(prelievo[5].text()).toBe('Contanti')
    // a categorized transfer shows its category total
    const versamento = rowWith(wrapper, 'Moneyfarm').findAll('td')
    expect(versamento[1].text()).toContain('200,00')
  })

  it('marks planned transfers like planned operations: prevista badge near the buttons, not near the day', () => {
    const wrapper = mountTable()
    const planned = rowWith(wrapper, 'Moneyfarm')
    expect(planned.classes()).toContain('table-secondary')
    expect(planned.text()).toContain('prevista')
    const dayCell = planned.findAll('td')[2]
    expect(dayCell.text()).toBe('15')
    expect(dayCell.text()).not.toContain('prevista')
  })

  it('has a + button on every row that prefills a similar movement', () => {
    const wrapper = mountTable()
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/new?type_id=1&sign=-')
    expect(hrefs).toContain('/operations/new?type_id=2&sign=+')
    expect(hrefs).toContain('/transfers/new?from=1&to=2&amount=100')
    expect(hrefs).toContain('/transfers/new?from=1&to=3&amount=200')
  })

  it('emits operation and transfer events with the right payloads', async () => {
    const wrapper = mountTable()
    const spesa = rowWith(wrapper, 'Alimentari', '30,00')
    const prelievo = rowWith(wrapper, 'Contanti')
    const planned = rowWith(wrapper, 'Moneyfarm')

    await spesa.find('button.btn-danger').trigger('click')
    expect(wrapper.emitted('destroy')).toEqual([[1]])

    await prelievo.find('button[title="Elimina il trasferimento"]').trigger('click')
    expect(wrapper.emitted('destroy-transfer')).toEqual([[7]])

    await planned.find('button[title="Conferma come trasferimento reale"]').trigger('click')
    expect(wrapper.emitted('realize-transfer')).toEqual([[{ id: 42, date: '2026-03-15' }]])

    await planned.find('button[title="Elimina questa occorrenza prevista"]').trigger('click')
    expect(wrapper.emitted('suppress-transfer')).toEqual([[{ id: 42, date: '2026-03-15' }]])
  })

  it('shows the note popup for realized rows with a note', async () => {
    const wrapper = mountTable()
    const prelievo = rowWith(wrapper, 'Contanti')
    const noteButton = prelievo.findAll('button').find((b) => b.text() === 'Note')!
    await noteButton.trigger('click')
    expect(wrapper.find('.card.shadow').text()).toContain('prelievo')
  })

  it('sums day subtotals numerically even if amounts arrive as strings', () => {
    // regression: BigDecimal used to serialize as a string and the reduce
    // concatenated them instead of adding
    const stringAmounts = TRANSFERS.map((t) => ({ ...t, amount: String(t.amount) as unknown as number }))
    const stringOps = OPERATIONS.map((o) => ({ ...o, amount: String(o.amount) as unknown as number }))
    const wrapper = mountTable(stringAmounts, stringOps)
    const text = wrapper.text()
    expect(text).toContain('50,00')
    expect(text).not.toContain('03020')
  })

  it('renders no transfers total when the list is empty', () => {
    const wrapper = mountTable([])
    expect(wrapper.text()).not.toContain('Totale Trasferimenti')
  })
})
