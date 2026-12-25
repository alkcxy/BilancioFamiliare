import { describe, it, expect, vi, beforeEach } from 'vitest'
import { reactive } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../stores/operations'
import FilterTypes from '../views/FilterTypes.vue'
import BarChart from '../components/charts/BarChart.vue'
import LineChart from '../components/charts/LineChart.vue'
import { op } from './fixtures/operation'
import type { Type } from '../types'

const route = reactive({ params: { year: '2026' } })

vi.mock('vue-router', () => ({
  useRoute: () => route,
}))

const typeA = { id: 1, name: 'Spesa A' } as Type
const typeB = { id: 2, name: 'Stipendio' } as Type

vi.mock('../services/transferService', () => ({
  transferService: {
    calendarMonth: vi.fn().mockResolvedValue([]),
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
    periodSummary: vi.fn().mockResolvedValue({
      year: 2026,
      month: null,
      consolidated: false,
      spending: { income_ref: 0, total_spending: 0, over: false, by_type: [] },
      limits: { year: 2026, income_ref: 0, total_limit: 0, over: false, by_type: [] },
      savings: { rows: [], altro: null, total_limit: 0, total_spent: 0, variance: 0, over: false },
      spending_top: {
        month: null,
        year: { top_absolute: [], top_over_amount: [], top_over_pct: [] },
        year_with_roof: [],
        year_no_roof: [],
      },
    }),
    chartData: chartDataMock,
    spendingLimitStatus: vi.fn(),
  },
}))

const MONTH_LABELS = ['Gen', 'Feb', 'Mar', 'Apr', 'Mag', 'Giu', 'Lug', 'Ago', 'Set', 'Ott', 'Nov', 'Dic']

const MONTH_CHART = {
  per_year: { labels: ['2026'], datasets: [] },
  per_day_by_sign: [],
  per_month_by_sign: [
    {
      cat: 'Uscite',
      by_year: [
        {
          year: '2026',
          data: {
            labels: MONTH_LABELS,
            datasets: [{ label: 'Spesa A', data: [0, 0, 100, 0, 0, 0, 0, 0, 0, 0, 0, 0], background_color: '#FF6384' }],
          },
        },
      ],
    },
  ],
  per_day: null, saldo_today: 0,
}

const STUBS = { RouterLink: true, BarChart: true, LineChart: true }

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms))

describe('YearView monthly per-type charts', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
    route.params.year = '2026'
    chartDataMock.mockResolvedValue(MONTH_CHART)
    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 1 }, { year: 2025, max: 0 }])
    store.setYear(2026, [op({ id: 1, year: 2026, date: '2026-03-01' })])
  })

  it('loads charts without type_ids and renders per_month_by_sign as BarChart, not LineChart', async () => {
    const { default: YearView } = await import('../views/operations/YearView.vue')
    const wrapper = mount(YearView, { global: { stubs: STUBS } })
    await flushPromises()

    expect(chartDataMock).toHaveBeenCalledWith([2026], undefined, undefined, false)
    expect(wrapper.findComponent(BarChart).exists()).toBe(true)
    expect(wrapper.findComponent(LineChart).exists()).toBe(false)
    const bar = wrapper.findComponent(BarChart)
    expect(bar.props('data').datasets[0].label).toBe('Spesa A')
    expect(bar.props('data').datasets[0].background_color).toBe('#FF6384')
    wrapper.unmount()
  })

  it('reloads charts with type_ids when the FilterTypes selection changes', async () => {
    const { default: YearView } = await import('../views/operations/YearView.vue')
    const wrapper = mount(YearView, { global: { stubs: STUBS } })
    await flushPromises()
    chartDataMock.mockClear()

    wrapper.findComponent(FilterTypes).vm.$emit('changed', [typeA])
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenCalledWith([2026], [1], undefined, false)

    // typeB is not used in 2026, so it is discarded from the effective filter
    wrapper.findComponent(FilterTypes).vm.$emit('changed', [typeA, typeB])
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenLastCalledWith([2026], [1], undefined, false)

    // clearing the filter loads all types again (no type_ids param)
    wrapper.findComponent(FilterTypes).vm.$emit('changed', [])
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenLastCalledWith([2026], undefined, undefined, false)
    wrapper.unmount()
  })
})
