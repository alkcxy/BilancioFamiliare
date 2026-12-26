import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import TableMonth from '../views/operations/TableMonth.vue'
import { op } from './fixtures/operation'
import type { CalendarTransfer } from '../types'

const RouterLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

const N26 = { id: 1, name: 'Conto UniCredit', iban: '', cash: false }

const OPERATIONS = [
  op({ id: 3, sign: '+', amount: 1000, day: 1, type_id: 2, type: { id: 2, name: 'Stipendio' }, account_id: 1, account: N26 }),
  op({ id: 1, sign: '-', amount: 30, day: 5, note: 'spesa', type_id: 1, type: { id: 1, name: 'Alimentari' }, account_id: 1, account: N26 }),
  op({ id: 2, sign: '-', amount: 20, day: 12, type_id: 1, type: { id: 1, name: 'Alimentari' }, account_id: 1, account: N26 }),
  op({ id: 4, sign: '-', amount: 100, day: 20, type_id: 5, type: { id: 5, name: 'Investimenti' }, account_id: 1, account: N26 }),
]

const TRANSFERS: CalendarTransfer[] = [
  {
    id: 9, date: '2026-03-03', year: 2026, month: 3, day: 3, amount: 100, note: 'prelievo', adjustment: false, direction: 'internal', signed_amount: 0,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 2, name: 'Contanti', kind: 'cash' },
    user: { id: 1, name: 'Tester' },
  },
  {
    id: 10, date: '2026-03-08', year: 2026, month: 3, day: 8, amount: 50, note: '', adjustment: false, direction: 'internal', signed_amount: 0,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 2, name: 'Contanti', kind: 'cash' },
    user: { id: 1, name: 'Tester' },
  },
  {
    id: 12, date: '2026-03-09', year: 2026, month: 3, day: 9, amount: 40, note: '', adjustment: false, direction: 'internal', signed_amount: 0,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 2, name: 'Contanti', kind: 'cash' },
    user: { id: 1, name: 'Tester' },
    type: { id: 6, name: 'Risparmio' },
  },
  {
    id: 7, date: '2026-03-15', year: 2026, month: 3, day: 15, amount: 350, note: '', adjustment: false, direction: 'invested', signed_amount: 350,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 3, name: 'Moneyfarm', kind: 'investment' },
    user: { id: 1, name: 'Tester' },
  },
  {
    id: 8, date: '2026-03-18', year: 2026, month: 3, day: 18, amount: 200, note: '', adjustment: false, direction: 'invested', signed_amount: 200,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 3, name: 'Moneyfarm', kind: 'investment' },
    user: { id: 1, name: 'Tester' },
    type: { id: 5, name: 'Investimenti' },
  },
  {
    id: null, date: '2026-03-25', year: 2026, month: 3, day: 25, amount: 200, note: 'versamento', adjustment: false, direction: 'invested', signed_amount: 200,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 3, name: 'Moneyfarm', kind: 'investment' },
    user: { id: 1, name: 'Tester' },
    type: { id: 5, name: 'Investimenti' },
    planned: true, master_id: 42, rule_id: 7,
  },
]

function mountTable(transfers: CalendarTransfer[] = TRANSFERS, operations = OPERATIONS) {
  return mount(TableMonth, {
    props: { operations, transfers },
    global: { stubs: { RouterLink: RouterLinkStub } },
  })
}

function dataRows(wrapper: ReturnType<typeof mountTable>) {
  return wrapper.findAll('tbody tr').filter((r) => r.findAll('td').length > 0)
}

// first row of a group carries the rowspanned Tipo and Subtotale cells (9 tds),
// the other rows of the group have 7
function groupFirstRows(wrapper: ReturnType<typeof mountTable>) {
  return dataRows(wrapper).filter((r) => r.findAll('td').length === 9)
}

function rowWith(wrapper: ReturnType<typeof mountTable>, ...texts: string[]) {
  const row = dataRows(wrapper).find((r) => texts.every((t) => r.text().includes(t)))
  if (!row) throw new Error(`riga con "${texts.join('", "')}" non trovata`)
  return row
}

describe('TableMonth a gruppi alfabetici', () => {
  it('has the agreed columns', () => {
    const wrapper = mountTable()
    const headers = wrapper.findAll('thead th').map((th) => th.text())
    expect(headers).toEqual(['Tipo', 'Subtotale', 'Giorno', 'Utente', 'Conto in uscita', 'Conto in entrata', 'Importo', 'Note', ''])
  })

  it('has no income/expense section split: the account columns show the direction', () => {
    const wrapper = mountTable()
    const headers = wrapper.findAll('th').map((th) => th.text())
    expect(headers).not.toContain('Uscite')
    expect(headers).not.toContain('Entrate')
    expect(headers).not.toContain('Trasferimenti interni')
  })

  it('sorts all groups alphabetically in one flow', () => {
    const wrapper = mountTable()
    const labels = groupFirstRows(wrapper).map((r) => r.findAll('td')[0].text())
    expect(labels).toHaveLength(6)
    expect(labels[0]).toContain('Alimentari')
    expect(labels[1]).toContain('Conto UniCredit → Contanti')
    expect(labels[2]).toContain('Conto UniCredit → Moneyfarm')
    expect(labels[3]).toContain('Investimenti')
    expect(labels[4]).toContain('Risparmio')
    expect(labels[5]).toContain('Stipendio')
  })

  it('shows the group subtotal on the first row of each group', () => {
    const wrapper = mountTable()
    const subtotals = groupFirstRows(wrapper).map((r) => r.findAll('td')[1].text())
    expect(subtotals[0]).toContain('50,00')    // Alimentari: 30 + 20
    expect(subtotals[1]).toContain('150,00')   // coppia N26 -> Contanti: 100 + 50
    expect(subtotals[2]).toContain('350,00')   // coppia N26 -> Moneyfarm
    expect(subtotals[3]).toContain('500,00')   // Investimenti: 200 + 100 + 200
    expect(subtotals[4]).toContain('40,00')    // Risparmio
    expect(subtotals[5]).toContain('1000,00')  // Stipendio
  })

  it('nets refunds inside a spending group and keeps gross totals for the others', () => {
    const operations = [
      op({ id: 1, sign: '-', amount: 100, day: 2, type_id: 1, type: { id: 1, name: 'Alimentari' } }),
      op({ id: 2, sign: '+', amount: 30, day: 3, type_id: 1, type: { id: 1, name: 'Alimentari' } }),
      op({ id: 3, sign: '+', amount: 1000, day: 1, type_id: 2, type: { id: 2, name: 'Stipendio' } }),
    ]
    const transfers: CalendarTransfer[] = [
      {
        id: 9, date: '2026-03-03', year: 2026, month: 3, day: 3, amount: 50, note: '', adjustment: false,
        direction: 'internal', signed_amount: 0,
        from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
        to_account: { id: 2, name: 'Contanti', kind: 'cash' },
        user: { id: 1, name: 'Tester' },
      },
    ]
    const wrapper = mountTable(transfers, operations)
    const subtotals = groupFirstRows(wrapper).map((r) => r.findAll('td')[1].text())
    // alphabetical groups: Alimentari, Conto UniCredit -> Contanti, Stipendio
    expect(subtotals[0]).toContain('70,00')    // Alimentari: 100 cost - 30 refund
    expect(subtotals[1]).toContain('50,00')    // internal pair: gross moved amount
    expect(subtotals[2]).toContain('1000,00')  // pure income group: gross, positive
  })

  it('puts categorized transfers in their category group, also when internal', () => {
    const wrapper = mountTable()
    // the internal transfer with category Risparmio stays in the Risparmio group
    const risparmio = rowWith(wrapper, 'Risparmio', '40,00')
    expect(risparmio.findAll('td').length).toBe(9)
    // the uncategorized internal transfers stay in the account-pair group
    const prelievo = rowWith(wrapper, 'Contanti', '100,00')
    expect(prelievo.findAll('td').length).toBe(9)
  })

  it('sorts rows by day inside each group', () => {
    const wrapper = mountTable()
    const rows = dataRows(wrapper)
    const start = rows.findIndex((r) => r.text().includes('Investimenti') && r.findAll('td').length === 9)
    const days = rows.slice(start, start + 3).map((r) => {
      const cells = r.findAll('td')
      return cells.length === 9 ? cells[2].text() : cells[0].text()
    })
    expect(days).toEqual(['18', '20', '25'])
  })

  it('puts operation accounts in the outgoing or incoming column by sign', () => {
    const wrapper = mountTable()
    const spesa = rowWith(wrapper, 'Alimentari', '30,00').findAll('td')
    expect(spesa[4].text()).toBe('Conto UniCredit')
    expect(spesa[5].text()).toBe('')
    const stipendio = rowWith(wrapper, 'Stipendio').findAll('td')
    expect(stipendio[4].text()).toBe('')
    expect(stipendio[5].text()).toBe('Conto UniCredit')
  })

  it('marks planned rows like the operations table: prevista badge near the buttons', () => {
    const wrapper = mountTable()
    const planned = rowWith(wrapper, 'prevista')
    expect(planned.classes()).toContain('table-secondary')
    expect(planned.text()).toContain('Moneyfarm')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/recurrences/7/edit')
    const actions = planned
      .findAll('button, a')
      .map((el) => el.attributes('title'))
      .filter((t): t is string => t != null)
    expect(actions).toEqual([
      'Conferma come trasferimento reale',
      'Modifica la ricorrenza',
      'Elimina questa occorrenza prevista',
    ])
  })

  it('has a + button on every group that prefills a similar movement', () => {
    const wrapper = mountTable()
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/new?type_id=1&sign=-')
    expect(hrefs).toContain('/operations/new?type_id=5&sign=-')
    expect(hrefs).toContain('/transfers/new?from=1&to=2&amount=100')
    expect(hrefs).toContain('/transfers/new?from=1&to=3&amount=350')
    // the Risparmio group prefills the category too
    expect(hrefs).toContain('/transfers/new?from=1&to=2&type_id=6&amount=40')
  })

  it('has a detail button on transfer rows like on operation rows', () => {
    const wrapper = mountTable()
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/1')
    expect(hrefs).toContain('/transfers/9')
    expect(hrefs).toContain('/transfers/7')
  })

  it('emits operation and transfer events with the right payloads', async () => {
    const wrapper = mountTable()
    const spesa = rowWith(wrapper, 'Alimentari', '30,00')
    const prelievo = rowWith(wrapper, 'Contanti', '100,00')
    const planned = rowWith(wrapper, 'prevista')

    await spesa.find('button.btn-danger').trigger('click')
    expect(wrapper.emitted('destroy')).toEqual([[1]])

    await prelievo.find('button[title="Elimina il trasferimento"]').trigger('click')
    expect(wrapper.emitted('destroy-transfer')).toEqual([[9]])

    await planned.find('button[title="Conferma come trasferimento reale"]').trigger('click')
    expect(wrapper.emitted('realize-transfer')).toEqual([[{ id: 42, date: '2026-03-25' }]])

    await planned.find('button[title="Elimina questa occorrenza prevista"]').trigger('click')
    expect(wrapper.emitted('suppress-transfer')).toEqual([[{ id: 42, date: '2026-03-25' }]])
  })

  it('shows the note popup for realized rows with a note', async () => {
    const wrapper = mountTable()
    const prelievo = rowWith(wrapper, 'Contanti', '100,00')
    const noteButton = prelievo.findAll('button').find((b) => b.text() === 'Note')!
    await noteButton.trigger('click')
    expect(wrapper.find('.card.shadow').text()).toContain('prelievo')
  })

  it('shows the three counters and both balances in the footer', () => {
    const disinvested: CalendarTransfer = {
      id: 20, date: '2026-03-28', year: 2026, month: 3, day: 28, amount: 200, note: '', adjustment: false,
      direction: 'disinvested', signed_amount: -200,
      from_account: { id: 3, name: 'Moneyfarm', kind: 'investment' },
      to_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
      user: { id: 1, name: 'Tester' },
    }
    const wrapper = mountTable([...TRANSFERS, disinvested])
    const text = wrapper.text()
    // entrate: solo lo stipendio (i girconti interni non contano)
    expect(text).toContain('Totale Entrate: 1000,00')
    // uscite: operations 30 + 20 + 100; i versamenti in investment contano a parte
    expect(text).toContain('Totale Uscite: 150,00')
    // investiti: netto 350 + 200 + 200 planned - 200 disinvested
    expect(text).toContain('Totale Investiti: 550,00')
    const rows = wrapper.findAll('tbody tr')
    const lastRows = rows.slice(-2).map((r) => r.findAll('th').map((c) => c.text()))
    expect(lastRows[0][0]).toContain('Saldo spendibile')
    expect(lastRows[0][1]).toContain('300,00') // 1000 - 150 - 550
    expect(lastRows[1][0]).toContain('Saldo patrimonio')
    expect(lastRows[1][1]).toContain('850,00') // 1000 - 150
  })

  it('sums group subtotals numerically even if amounts arrive as strings', () => {
    const stringAmounts = TRANSFERS.map((t) => ({ ...t, amount: String(t.amount) as unknown as number }))
    const stringOps = OPERATIONS.map((o) => ({ ...o, amount: String(o.amount) as unknown as number }))
    const wrapper = mountTable(stringAmounts, stringOps)
    const text = wrapper.text()
    expect(text).toContain('50,00')
    expect(text).not.toContain('03020')
  })
})
