import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { reactive } from 'vue'
import { useOperationsStore } from '../stores/operations'
import YearView from '../views/operations/YearView.vue'
import MonthView from '../views/operations/MonthView.vue'
import HomeView from '../views/HomeView.vue'
import SavingsVsLimitsCard from '../components/SavingsVsLimitsCard.vue'
import { MONTHS } from '../utils/months'
import { operationService } from '../services/operationService'
import { op } from './fixtures/operation'
import type { PeriodSummary, SavingsSummary } from '../types'

const route = reactive({ params: { year: '2026', month: '3' } })

vi.mock('vue-router', () => ({
  useRoute: () => route,
  createRouter: () => ({ beforeEach: () => {} }),
  createWebHistory: () => ({}),
}))

const emptyTop = { top_absolute: [], top_over_amount: [], top_over_pct: [] }

function summaryOf(year: number, month: number | null, savings: SavingsSummary): PeriodSummary {
  return {
    year,
    month,
    consolidated: false,
    spending: { income_ref: 0, total_spending: 0, over: false, by_type: [], planned_total: 0, planned_by_type: [], planned: [] },
    limits: { year, income_ref: 0, total_limit: 0, over: false, by_type: [] },
    savings,
    spending_top: { month: month ? emptyTop : null, year: emptyTop, year_with_roof: [], year_no_roof: [] },
    income_by_user: [],
  }
}

const yearSavings: SavingsSummary = {
  rows: [
    { type_id: 2, name: 'Auto', limit: 6000, spent: 200, saved: 5800, pct: 96.67 },
    { type_id: 1, name: 'Casa', limit: 1200, spent: 300, saved: 900, pct: 75 },
  ],
  altro: null,
  total_limit: 7200,
  total_spent: 500,
  variance: 6700,
  over: false,
}

const monthSavings: SavingsSummary = {
  rows: [{ type_id: 2, name: 'Auto', limit: 500, spent: 200, saved: 300, pct: 60 }],
  altro: null,
  total_limit: 600,
  total_spent: 500,
  variance: 100,
  over: false,
}

vi.mock('../services/operationService', () => ({
  operationService: {
    year: vi.fn(),
    month: vi.fn(),
    getMax: vi.fn(),
    destroy: vi.fn(),
    spendingVsIncome: vi.fn().mockResolvedValue(null),
    forecast: vi.fn().mockResolvedValue(null),
    periodSummary: vi.fn(),
    chartData: vi.fn().mockResolvedValue({
      per_year: { labels: [], datasets: [] },
      per_day_by_sign: [],
      per_month_by_sign: [],
      per_day: null, saldo_today: 0,
    }),
    spendingLimitStatus: vi.fn(),
  },
}))

vi.mock('../services/transferService', () => ({
  transferService: {
    calendarMonth: vi.fn().mockResolvedValue([]),
    calendarYear: vi.fn().mockResolvedValue([]),
  },
}))

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([] as never) },
}))

const ops2026 = [op({ id: 1, sign: '+', amount: 1200, type_id: 9, year: 2026, month: 3 })]
const ops2025 = [op({ id: 50, sign: '+', amount: 1200, type_id: 9, year: 2025, month: 5 })]

const stubs = { RouterLink: true, BarChart: true, LineChart: true }

async function flush() {
  await new Promise((r) => setTimeout(r, 0))
  await new Promise((r) => setTimeout(r, 0))
}

beforeEach(() => {
  setActivePinia(createPinia())
  vi.clearAllMocks()
  const store = useOperationsStore()
  store.setMax([{ year: 2026, max: 3 }, { year: 2025, max: 1 }])
  store.setYear(2026, ops2026)
  store.setYear(2025, ops2025)
  vi.mocked(operationService.year).mockImplementation(async (y: number) => (y === 2026 ? ops2026 : ops2025) as never)
  vi.mocked(operationService.month).mockResolvedValue(ops2026 as never)
  vi.mocked(operationService.periodSummary).mockImplementation(async (y: number, m?: number) =>
    (m ? summaryOf(y, m, monthSavings) : summaryOf(y, null, yearSavings)) as never,
  )
})

describe('YearView savings card', () => {
  it('shows the savings vs limits card with rows and the positive variance footer', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    const card = wrapper.findComponent(SavingsVsLimitsCard)
    expect(card.exists()).toBe(true)
    expect(card.text()).toContain('Risparmi sui limiti di spesa 2026')
    expect(card.text()).toContain('Auto')
    expect(card.text()).toContain('5800,00')
    expect(card.text()).toContain('Casa')
    expect(card.text()).toContain('900,00')
    expect(card.text()).toContain('6700,00')
    expect(card.text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })

  it('shows the card for a future year with every limit fully saved', async () => {
    route.params = { year: '2027', month: '3' }
    const store = useOperationsStore()
    store.setYear(2027, [])
    vi.mocked(operationService.periodSummary).mockResolvedValue(
      summaryOf(2027, null, { rows: [], altro: null, total_limit: 7200, total_spent: 0, variance: 7200, over: false }) as never,
    )
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    const card = wrapper.findComponent(SavingsVsLimitsCard)
    expect(card.text()).toContain('Risparmi sui limiti di spesa 2027')
    expect(card.text()).toContain('7200,00')
    expect(card.text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })
})

describe('MonthView savings card', () => {
  it('shows the savings vs monthly limits card for the viewed month', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    const card = wrapper.findComponent(SavingsVsLimitsCard)
    expect(card.exists()).toBe(true)
    expect(card.text()).toContain('Risparmi sui limiti di spesa — Marzo 2026')
    expect(card.text()).toContain('Auto')
    expect(card.text()).toContain('300,00')
    expect(card.text()).not.toContain('Casa')
    expect(card.text()).toContain('100,00')
    expect(card.text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })
})

describe('HomeView savings cards', () => {
  it('shows the current-year and current-month savings cards', async () => {
    route.params = {} as any
    const wrapper = mount(HomeView, { global: { stubs: { ...stubs, FilterYears: true, FilterTypes: true } } })
    await flush()
    await wrapper.vm.$nextTick()

    const cards = wrapper.findAllComponents(SavingsVsLimitsCard)
    expect(cards.length).toBe(2)
    const currentYear = new Date().getFullYear()
    const cm = new Date().getMonth() + 1
    expect(cards[0].text()).toContain(`Risparmi sui limiti di spesa ${currentYear}`)
    expect(cards[0].text()).toContain('6700,00')
    expect(cards[0].text()).toContain('Sotto i limiti')
    expect(cards[1].text()).toContain(`Risparmi sui limiti di spesa — ${MONTHS[cm - 1].name} ${currentYear}`)
    expect(cards[1].text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })
})
