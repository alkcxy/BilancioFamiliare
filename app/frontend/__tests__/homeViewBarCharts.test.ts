import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../stores/operations'
import FilterYears from '../views/FilterYears.vue'
import FilterTypes from '../views/FilterTypes.vue'
import BarChart from '../components/charts/BarChart.vue'
import LineChart from '../components/charts/LineChart.vue'
import { op } from './fixtures/operation'
import type { Type } from '../types'

const typeA = { id: 1, name: 'Spesa A' } as Type

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([typeA]) },
}))

const chartDataMock = vi.hoisted(() => vi.fn())
const yearMock = vi.hoisted(() => vi.fn())

vi.mock('../services/operationService', () => ({
  operationService: {
    getMax: vi.fn().mockResolvedValue([]),
    year: yearMock,
    spendingVsIncome: vi.fn().mockResolvedValue(null),
    periodSummary: vi.fn().mockResolvedValue(null),
    chartData: chartDataMock,
    spendingLimitStatus: vi.fn(),
  },
}))

vi.mock('../services/accountService', () => ({
  accountService: { summary: vi.fn().mockResolvedValue(null) },
}))

const MONTH_LABELS = ['Gen', 'Feb', 'Mar', 'Apr', 'Mag', 'Giu', 'Lug', 'Ago', 'Set', 'Ott', 'Nov', 'Dic']

const CHARTS = {
  per_year: {
    labels: ['2026'],
    datasets: [{ label: 'Uscite', data: [500], background_color: '#FF6384' }],
  },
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

const STUBS = {
  RouterLink: true,
  BarChart: true,
  LineChart: true,
  AccountsOverview: true,
  SpendingVsIncomeBar: true,
  MonthSpendingTop: true,
  SavingsVsLimitsCard: true,
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms))

describe('HomeView monthly per-type charts', () => {
  const currentYear = new Date().getFullYear()

  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
    chartDataMock.mockResolvedValue(CHARTS)
    const store = useOperationsStore()
    store.setMax([{ year: currentYear, max: 1 }])
    yearMock.mockImplementation(async (y: number) => {
      const ops = y === currentYear ? [op({ id: 1, year: currentYear, date: `${currentYear}-03-01` })] : []
      store.setYear(y, ops)
      return ops
    })
  })

  it('renders per_month_by_sign as BarChart (not LineChart) and keeps the type filter on all charts', async () => {
    const { default: HomeView } = await import('../views/HomeView.vue')
    const wrapper = mount(HomeView, { global: { stubs: STUBS } })
    await flushPromises()

    // initial load: current year, no type filter
    expect(chartDataMock).toHaveBeenCalledWith([currentYear], undefined, undefined, false)

    // select the year in FilterYears so the chart cards render
    wrapper.findComponent(FilterYears).vm.$emit('changed', [currentYear])
    await flushPromises()
    await wrapper.vm.$nextTick()

    // per_year and per_month_by_sign are bar charts; no line chart remains
    expect(wrapper.findAllComponents(BarChart).length).toBe(2)
    expect(wrapper.findComponent(LineChart).exists()).toBe(false)
    const monthlyBar = wrapper.findAllComponents(BarChart)[1]
    expect(monthlyBar.props('data').datasets[0].label).toBe('Spesa A')
    expect(monthlyBar.props('data').datasets[0].background_color).toBe('#FF6384')

    // changing the type filter reloads all charts with type_ids
    chartDataMock.mockClear()
    wrapper.findComponent(FilterTypes).vm.$emit('changed', [typeA])
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenCalledWith([currentYear], [1], undefined, false)

    // clearing the filter reloads without type_ids
    wrapper.findComponent(FilterTypes).vm.$emit('changed', [])
    await sleep(400)
    await flushPromises()
    expect(chartDataMock).toHaveBeenLastCalledWith([currentYear], undefined, undefined, false)
    wrapper.unmount()
  })
})
