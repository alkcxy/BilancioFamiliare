import { describe, it, expect } from 'vitest'
import { mount, type DOMWrapper, type VueWrapper } from '@vue/test-utils'
import TableYear from '../views/operations/TableYear.vue'
import type { CalendarTransfer, Direction, Operation } from '../types'

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

const bank = { id: 1, name: 'Conto UniCredit', kind: 'bank' }
const cash = { id: 2, name: 'Contanti', kind: 'cash' }
const broker = { id: 3, name: 'Moneyfarm', kind: 'investment' }

function op(over: Record<string, unknown>): Operation {
  const o = {
    id: 1, sign: '-', amount: 100, month: 1, day: 5, date: '2026-01-05', year: 2026,
    type_id: 1, type: { id: 1, name: 'Alimentari', spending_limit: null, spending_roof: null },
    user: { id: 1, name: 'Tester' }, note: null, ...over,
  } as unknown as Operation
  o.direction = (o.sign === '-' ? 'cost' : 'income') as Direction
  o.signed_amount = o.sign === '-' ? Number(o.amount) : -Number(o.amount)
  return o
}

// signed amount follows the direction, like Movement.signed_value
function signedOf(direction: Direction, amount: number): number {
  if (direction === 'cost' || direction === 'invested') return amount
  if (direction === 'income' || direction === 'disinvested') return -amount
  return 0
}

function tr(over: Record<string, unknown>): CalendarTransfer {
  const t = {
    id: 10, date: '2026-02-15', year: 2026, month: 2, day: 15, amount: 300, note: null,
    adjustment: false, sign: null, from_account: bank, to_account: broker, direction: 'invested',
    type: { id: 5, name: 'Investimenti' }, ...over,
  } as unknown as CalendarTransfer
  t.signed_amount = signedOf(t.direction, Number(t.amount))
  return t
}

const OPERATIONS = [
  op({ id: 1 }),
  op({ id: 2, sign: '+', amount: 1200, type_id: 2, type: { id: 2, name: 'Stipendio', spending_limit: null, spending_roof: null } }),
]

const TRANSFERS = [
  // categorized invested: merges into the Investimenti row of the Spese section
  tr({ id: 10 }),
  // uncategorized invested: own account-pair row in Spese
  tr({ id: 11, type: null, amount: 150, month: 3, date: '2026-03-15' }),
  // uncategorized disinvested (withdrawal from the broker): pair row in Entrate
  tr({ id: 12, type: null, amount: 80, month: 4, date: '2026-04-15', from_account: broker, to_account: bank, direction: 'disinvested' }),
  // internal transfer between spendable accounts: Giroconti interni section
  tr({ id: 13, type: null, amount: 200, month: 5, date: '2026-05-15', to_account: cash, direction: 'internal' }),
  // categorized disinvested: merges into the Investimenti row of the Entrate section
  tr({ id: 14, amount: 50, month: 6, date: '2026-06-15', from_account: broker, to_account: bank, direction: 'disinvested' }),
  // adjustment out: pair row with the external side in Spese
  tr({ id: 15, type: null, amount: 20, month: 7, date: '2026-07-15', to_account: null, adjustment: true, sign: '-', direction: 'cost' }),
  // planned occurrence: sums into the cells like planned operations do
  tr({ id: null, type: null, amount: 100, month: 8, date: '2026-08-15', planned: true, master_id: 9 }),
]

function mountTable(transfers: CalendarTransfer[] = TRANSFERS) {
  return mount(TableYear, {
    props: { operations: OPERATIONS, operationsPrev: [], transfers, transfersPrev: [], year: 2026 },
    global: GLOBAL_STUBS,
  })
}

type Row = DOMWrapper<Element>

function firstCellText(tr: Row): string {
  return tr.find('td, th').text().replace('+', '').trim()
}

function rowByLabel(wrapper: VueWrapper, label: string): Row | undefined {
  return wrapper.findAll('tr').find((tr) => firstCellText(tr).startsWith(label))
}

function cellTexts(tr: Row): string[] {
  return tr.findAll('td, th').map((c) => c.text())
}

describe('TableYear with transfers', () => {
  it('keeps the four sections by cash direction', () => {
    const wrapper = mountTable()
    const text = wrapper.text()
    expect(text).toContain('Spese del 2026')
    expect(text).toContain('Entrate del 2026')
    expect(text).toContain('Investiti del 2026')
    expect(text).toContain('Giroconti interni del 2026')
  })

  it('merges categorized invested and disinvested transfers into one net row of the Investiti section', () => {
    const wrapper = mountTable()
    const rows = wrapper.findAll('tr').filter((tr) => firstCellText(tr).startsWith('Investimenti'))
    expect(rows).toHaveLength(1)
    const cells = cellTexts(rows[0])
    expect(cells[2]).toContain('300,00') // febbraio: versamento investito
    expect(cells[6]).toContain('-50,00') // giugno: disinvestimento sottrae
    expect(cells[13]).toContain('250,00') // totale di riga netto
  })

  it('gives uncategorized transfers their own account-pair rows', () => {
    const wrapper = mountTable()
    const versamenti = rowByLabel(wrapper, 'Conto UniCredit → Moneyfarm')
    expect(versamenti).toBeDefined()
    const cells = cellTexts(versamenti!)
    expect(cells[3]).toContain('150,00') // marzo
    expect(cells[8]).toContain('100,00') // agosto: occorrenza planned
    expect(cells[13]).toContain('250,00') // totale di riga

    const prelievo = rowByLabel(wrapper, 'Moneyfarm → Conto UniCredit')
    expect(prelievo).toBeDefined()
    expect(cellTexts(prelievo!)[4]).toContain('-80,00') // aprile: disinvestimento in segno negativo

    const adjustment = rowByLabel(wrapper, 'Conto UniCredit → —')
    expect(adjustment).toBeDefined()
    expect(cellTexts(adjustment!)[7]).toContain('20,00') // luglio

    const interno = rowByLabel(wrapper, 'Conto UniCredit → Contanti')
    expect(interno).toBeDefined()
    expect(cellTexts(interno!)[5]).toContain('200,00') // maggio
  })

  it('counts the transfers by cash direction in the section totals', () => {
    const wrapper = mountTable()
    const totaleSpese = rowByLabel(wrapper, 'Totale Spese')
    expect(totaleSpese).toBeDefined()
    const cells = cellTexts(totaleSpese!)
    expect(cells[1]).toContain('100,00') // gennaio: solo la operation
    expect(cells[7]).toContain('20,00') // luglio: aggiustamento in uscita
    expect(cells[13]).toContain('120,00') // anno: 100 + 20, i versamenti investiti stanno nella loro sezione

    const totaleEntrate = rowByLabel(wrapper, 'Totale Entrate')
    expect(totaleEntrate).toBeDefined()
    expect(cellTexts(totaleEntrate!)[13]).toContain('1200,00') // anno: solo lo stipendio

    const totaleInvestiti = rowByLabel(wrapper, 'Totale Investiti')
    expect(totaleInvestiti).toBeDefined()
    const investitiCells = cellTexts(totaleInvestiti!)
    expect(investitiCells[2]).toContain('300,00') // febbraio
    expect(investitiCells[4]).toContain('-80,00') // aprile: disinvestimento sottrae
    expect(investitiCells[5]).toContain('0,00') // maggio: il girconto interno non conta
    expect(investitiCells[13]).toContain('420,00') // anno: 300 + 150 + 100 - 80 - 50
  })

  it('shows the spendable balance and the patrimonio balance on the signed amounts', () => {
    const wrapper = mountTable()

    const saldo = rowByLabel(wrapper, 'Saldo spendibile')
    expect(saldo).toBeDefined()
    const saldoCells = cellTexts(saldo!)
    expect(saldoCells[1]).toContain('1100,00') // gennaio: 1200 entrate - 100 uscite
    expect(saldoCells[2]).toContain('-300,00') // febbraio: versamento investito
    expect(saldoCells[4]).toContain('80,00') // aprile: disinvestimento rientra
    expect(saldoCells[5]).toContain('0,00') // maggio: girconto interno
    expect(saldoCells[13]).toContain('660,00') // anno: 1200 - 120 - 420 netto investito

    const patrimonio = rowByLabel(wrapper, 'Saldo patrimonio')
    expect(patrimonio).toBeDefined()
    const patrimonioCells = cellTexts(patrimonio!)
    expect(patrimonioCells[1]).toContain('1100,00') // gennaio: come il spendibile
    expect(patrimonioCells[2]).toContain('0,00') // febbraio: girconto verso investment
    expect(patrimonioCells[4]).toContain('0,00') // aprile: rientro da investment
    expect(patrimonioCells[7]).toContain('-20,00') // luglio: aggiustamento in uscita
    expect(patrimonioCells[13]).toContain('1080,00') // anno: 1200 entrate - 120 uscite
  })

  it('shows no transfer sections when there are no transfers', () => {
    const wrapper = mountTable([])
    const text = wrapper.text()
    expect(text).toContain('Spese del 2026')
    expect(text).toContain('Entrate del 2026')
    expect(text).not.toContain('Investiti del 2026')
    expect(text).not.toContain('Giroconti interni del 2026')
    expect(text).not.toContain('Moneyfarm')
  })
})
