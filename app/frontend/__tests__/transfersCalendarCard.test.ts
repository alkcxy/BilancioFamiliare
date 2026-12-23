import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import TransfersCalendarCard from '../components/TransfersCalendarCard.vue'
import type { CalendarTransfer } from '../types'

const ROWS: CalendarTransfer[] = [
  {
    id: 7, date: '2026-03-05', year: 2026, month: 3, day: 5, amount: 100, note: 'prelievo', adjustment: false,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 2, name: 'Contanti', kind: 'cash' },
  },
  {
    id: null, date: '2026-04-15', year: 2026, month: 4, day: 15, amount: 200, note: 'ricorrente', adjustment: false,
    from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
    to_account: { id: 3, name: 'Moneyfarm', kind: 'investment' },
    planned: true, master_id: 42,
  },
  {
    id: 9, date: '2026-03-06', year: 2026, month: 3, day: 6, amount: 50, note: 'saldo reale', adjustment: true,
    from_account: null,
    to_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
  },
]

const RouterLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

describe('TransfersCalendarCard', () => {
  it('renders nothing when there are no transfers', () => {
    const wrapper = mount(TransfersCalendarCard, { props: { transfers: [] } })
    expect(wrapper.find('table').exists()).toBe(false)
  })

  it('lists realized, planned and adjustment rows with their markers', () => {
    const wrapper = mount(TransfersCalendarCard, {
      props: { transfers: ROWS },
      global: { stubs: { RouterLink: RouterLinkStub } },
    })
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(3)
    const text = wrapper.text()
    expect(text).toContain('Conto UniCredit')
    expect(text).toContain('Contanti')
    expect(text).toContain('Moneyfarm')
    expect(text).toContain('05/03/2026')
    expect(text).toContain('Pianificato')
    expect(text).toContain('Aggiustamento')

    // the planned row is highlighted and has no edit link
    expect(rows[1].classes()).toContain('table-secondary')
    expect(rows[1].find('a').exists()).toBe(false)

    // realized rows link to the transfer edit form
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/7/edit')
    expect(hrefs).toContain('/transfers/9/edit')
  })
})
