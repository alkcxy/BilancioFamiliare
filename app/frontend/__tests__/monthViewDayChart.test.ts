import { describe, it, expect, vi, beforeEach } from 'vitest'
import { reactive } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../stores/operations'
import MonthView from '../views/operations/MonthView.vue'
import FilterTypes from '../views/FilterTypes.vue'
import BarChart from '../components/charts/BarChart.vue'
import { op } from './fixtures/operation'
import type { Type } from '../types'

const route = reactive({ params: { year: '2026', month: '3' } })

vi.mock('vue-router', () => ({
  useRoute: () => route,
}))

const typeA = { id: 1, name: 'Casa' } as Type

vi.mock('../services/transferService', () => ({
  transferService: {
    calendarMonth: vi.fn().mockResolvedValue([]),
    calendarYear: vi.fn().mockResolvedValue([]),
  },
}))

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([typeA]) },
}))

const chartDataMock = vi.hoisted(() => vi.fn())

const PER_DAY = {
  labels: Array.from({ length: 31 }, (_, i) => String(i + 1)),
  datasets: [
    { label: 'Uscite', data: Array(31).fill(0).map((_, i) => (i === 2 ? 150 : 0)), background_color: '#FF6384' },
    { label: 'Entrate', data: Array(31).fill(0).map((_, i) => (i === 0 ? 1000 : 0)), background_color: '#36A2EB' },
  ],
}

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

describe('MonthView per-day chart', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
    vi.clearAllMocks()
    chartDataMock.mockResolvedValue({
      per_year: { labels: ['2026'], datasets: [] },
      per_day_by_sign: [],
      per_month_by_sign: [],
      per_day: PER_DAY,
      saldo_today: 0,
    })
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 1 }])
    store.setYear(2026, [op({ id: 1, year: 2026, month: 3, day: 3 })])
  })

  it('loads chart_data with the month and renders the per-day totals as a BarChart', async () => {
    const wrapper = mount(MonthView, { global: { stubs: STUBS } })
    await flushPromises()

    expect(chartDataMock).toHaveBeenCalledWith([2026], undefined, 3, false)
    const bar = wrapper.findComponent(BarChart)
    expect(bar.exists()).toBe(true)
    expect(bar.props('data')).toEqual(PER_DAY)
    expect(wrapper.text()).toContain('Entrate/Uscite per Giorno')
    wrapper.unmount()
  })

  it('reloads the per-day chart with type_ids and month when the filter changes', async () => {
    const wrapper = mount(MonthView, { global: { stubs: STUBS } })
    await flushPromises()
    chartDataMock.mockClear()

    wrapper.findComponent(FilterTypes).vm.$emit('changed', [typeA])
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenCalledWith([2026], [1], 3, false)
    wrapper.unmount()
  })

  it('reloads the chart with the uncategorized flag when the sentinel filter is selected', async () => {
    const wrapper = mount(MonthView, { global: { stubs: STUBS } })
    await flushPromises()
    chartDataMock.mockClear()

    await wrapper.find('#t-uncategorized-transfers').setValue(true)
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenCalledWith([2026], undefined, 3, true)

    await wrapper.find('#t1').setValue(true)
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenCalledWith([2026], [1], 3, true)
    wrapper.unmount()
  })
})
