import { describe, it, expect, vi, beforeEach } from 'vitest'
import { reactive } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../stores/operations'
import MonthView from '../views/operations/MonthView.vue'
import TableMonth from '../views/operations/TableMonth.vue'
import FilterTypes from '../views/FilterTypes.vue'
import { op } from './fixtures/operation'
import type { CalendarTransfer, Type } from '../types'

const route = reactive({ params: { year: '2026', month: '3' } })

vi.mock('vue-router', () => ({
  useRoute: () => route,
}))

const typeA = { id: 1, name: 'Casa' } as Type
const typeB = { id: 2, name: 'Svago' } as Type

const calendarMonthMock = vi.hoisted(() => vi.fn())

vi.mock('../services/transferService', () => ({
  transferService: {
    calendarMonth: calendarMonthMock,
    calendarYear: vi.fn().mockResolvedValue([]),
  },
}))

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([typeA, typeB]) },
}))

const chartDataMock = vi.hoisted(() => vi.fn())

vi.mock('../services/operationService', () => ({
  operationService: {
    year: vi.fn().mockResolvedValue([]),
    month: vi.fn().mockResolvedValue([]),
    getMax: vi.fn().mockResolvedValue([]),
    destroy: vi.fn(),
    realize: vi.fn().mockResolvedValue({}),
    suppress: vi.fn().mockResolvedValue({}),
    periodSummary: vi.fn().mockResolvedValue({
      year: 2026,
      month: 3,
      consolidated: false,
      spending: { income_ref: 0, total_spending: 0, over: false, by_type: [] },
      limits: { year: 2026, income_ref: 0, total_limit: 0, over: false, by_type: [] },
      savings: { rows: [], altro: null, total_limit: 0, total_spent: 0, variance: 0, over: false },
      spending_top: { month: null, year: null, year_with_roof: [], year_no_roof: [] },
    }),
    chartData: chartDataMock,
    spendingLimitStatus: vi.fn(),
  },
}))

const STUBS = { RouterLink: true, BarChart: true }
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms))

const bank = { id: 1, name: 'N26', kind: 'bank' } as const
const cash = { id: 2, name: 'Contanti', kind: 'cash' } as const
const broker = { id: 3, name: 'Moneyfarm', kind: 'investment' } as const

function transfer(over: Partial<CalendarTransfer>): CalendarTransfer {
  const t = {
    id: 10,
    date: '2026-03-05',
    year: 2026,
    month: 3,
    day: 5,
    amount: 50,
    note: '',
    adjustment: false,
    direction: 'internal',
    from_account: bank,
    to_account: cash,
    user: { id: 1, name: 'Tester' },
    ...over,
  } as CalendarTransfer
  // the backend signed amount follows the direction unless pinned explicitly
  if (over.signed_amount === undefined) {
    const d = t.direction
    t.signed_amount = d === 'cost' || d === 'invested' ? Number(t.amount) : d === 'income' || d === 'disinvested' ? -Number(t.amount) : 0
  }
  return t
}

// amounts chosen so no subtotal collides with another group's row amount:
// Casa group = op 10 + transfer 50 -> subtotal 60; Svago = 70; pair = 80
const TRANSFERS = [
  transfer({ id: 10, amount: 50, note: 'versamento casa', type: { id: 1, name: 'Casa' }, direction: 'invested', to_account: broker }),
  transfer({ id: 11, amount: 70, note: 'versamento svago', type: { id: 2, name: 'Svago' }, direction: 'invested', to_account: broker }),
  transfer({ id: 12, amount: 80, note: 'prelievo contanti', type: null }),
]

function mountView() {
  return mount(MonthView, { global: { stubs: STUBS } })
}

function tableText(wrapper: ReturnType<typeof mountView>): string {
  return wrapper.findComponent(TableMonth).text()
}

describe('MonthView category filter on transfers', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
    vi.clearAllMocks()
    chartDataMock.mockResolvedValue({
      per_year: { labels: ['2026'], datasets: [] },
      per_day_by_sign: [],
      per_month_by_sign: [],
      per_day: { labels: [], datasets: [] },
      saldo_today: 0,
    })
    calendarMonthMock.mockResolvedValue(TRANSFERS)
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 1 }])
    store.setYear(2026, [op({ id: 1, year: 2026, month: 3, day: 3, amount: 10, type_id: 1, type: { id: 1, name: 'Casa' }, note: 'spesa casa' })])
  })

  it('without a filter every transfer stays visible', async () => {
    const wrapper = mountView()
    await flushPromises()
    const text = tableText(wrapper)
    expect(text).toContain('Casa')
    expect(text).toContain('Svago')
    expect(text).toContain('Contanti')
    expect(text).toContain('50,00')
    expect(text).toContain('70,00')
    expect(text).toContain('80,00')
    wrapper.unmount()
  })

  it('with a filter only the selected category stays: uncategorized and other-category transfers hide', async () => {
    const wrapper = mountView()
    await flushPromises()

    wrapper.findComponent(FilterTypes).vm.$emit('changed', [typeA])
    await sleep(400)
    await flushPromises()

    const text = tableText(wrapper)
    expect(text).toContain('Casa')
    expect(text).toContain('50,00')
    expect(text).not.toContain('Svago')
    expect(text).not.toContain('70,00')
    expect(text).not.toContain('80,00')
    expect(text).not.toContain('Contanti')
    wrapper.unmount()
  })

  it('a category used only by transfers is selectable and filters correctly', async () => {
    const wrapper = mountView()
    await flushPromises()

    wrapper.findComponent(FilterTypes).vm.$emit('changed', [typeB])
    await sleep(400)
    await flushPromises()

    const text = tableText(wrapper)
    expect(text).toContain('Svago')
    expect(text).toContain('70,00')
    expect(text).not.toContain('Casa')
    expect(text).not.toContain('50,00')
    expect(text).not.toContain('60,00')
    expect(text).not.toContain('80,00')
    expect(text).not.toContain('Contanti')
    wrapper.unmount()
  })

  it('the uncategorized transfers checkbox alone shows only transfers without category', async () => {
    const wrapper = mountView()
    await flushPromises()

    await wrapper.find('#t-uncategorized-transfers').setValue(true)
    await sleep(400)
    await flushPromises()

    const text = tableText(wrapper)
    expect(text).toContain('80,00')
    expect(text).toContain('Contanti')
    expect(text).not.toContain('50,00')
    expect(text).not.toContain('70,00')
    expect(text).not.toContain('10,00')
    expect(text).not.toContain('Casa')
    expect(text).not.toContain('Svago')
    wrapper.unmount()
  })

  it('the uncategorized transfers checkbox combines with a category', async () => {
    const wrapper = mountView()
    await flushPromises()

    await wrapper.find('#t-uncategorized-transfers').setValue(true)
    await wrapper.find('#t1').setValue(true)
    await sleep(400)
    await flushPromises()

    const text = tableText(wrapper)
    expect(text).toContain('Casa')
    expect(text).toContain('10,00')
    expect(text).toContain('50,00')
    expect(text).toContain('80,00')
    expect(text).not.toContain('Svago')
    expect(text).not.toContain('70,00')
    wrapper.unmount()
  })
})
