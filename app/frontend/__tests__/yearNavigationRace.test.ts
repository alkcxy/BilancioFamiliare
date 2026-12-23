import { describe, it, expect, vi, beforeEach } from 'vitest'
import { reactive } from 'vue'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { useOperationsStore } from '../stores/operations'
import TableYear from '../views/operations/TableYear.vue'
import { op } from './fixtures/operation'
import type { Operation } from '../types'

const route = reactive({ params: { year: '2026' } })

vi.mock('vue-router', () => ({
  useRoute: () => route,
}))

vi.mock('../services/transferService', () => ({
  transferService: {
    calendarMonth: vi.fn().mockResolvedValue([]),
    calendarYear: vi.fn().mockResolvedValue([]),
  },
}))

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([]) },
}))

const opYear = vi.hoisted(() => vi.fn())

vi.mock('../services/operationService', () => ({
  operationService: {
    year: opYear,
    periodSummary: vi.fn().mockResolvedValue({
      year: 2026, month: null, consolidated: false,
      spending: { income_ref: 0, total_spending: 0, over: false, by_type: [] },
      limits: { year: 2026, income_ref: 0, total_limit: 0, over: false, by_type: [] },
      savings: { rows: [], altro: null, total_limit: 0, total_spent: 0, variance: 0, over: false },
      spending_top: { month: null, year: { top_absolute: [], top_over_amount: [], top_over_pct: [] }, year_with_roof: [], year_no_roof: [] },
    }),
    chartData: vi.fn().mockResolvedValue({ per_year: { labels: [], datasets: [] }, per_day_by_sign: [], per_month_by_sign: [], per_day: null, saldo_today: 0 }),
    spendingLimitStatus: vi.fn(),
  },
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a><slot /></a>' },
    LineChart: true,
  },
}

describe('YearView vs. out-of-order fetch resolution during rapid navigation', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.clearAllMocks()
    route.params.year = '2026'
  })

  it('keeps the table scoped to the currently selected year even when an older request resolves last', async () => {
    const calls = new Map<number, ((ops: Operation[]) => void)[]>()
    opYear.mockImplementation(
      (year: number) =>
        new Promise<Operation[]>((resolve) => {
          const list = calls.get(year) ?? []
          list.push((ops) => {
            useOperationsStore().setYear(year, ops)
            resolve(ops)
          })
          calls.set(year, list)
        }),
    )

    const { default: YearView } = await import('../views/operations/YearView.vue')
    const wrapper = mount(YearView, { global: GLOBAL_STUBS })
    await flushPromises()

    // switch to 2025 before the 2026 requests resolve
    route.params.year = '2025'
    await flushPromises()

    // the 2025 requests resolve first, the stale 2026 ones last
    for (const c of calls.get(2025) ?? []) c([op({ id: 2, year: 2025, date: '2025-11-02' })])
    await flushPromises()
    for (const c of calls.get(2026) ?? []) c([op({ id: 1, year: 2026, date: '2026-03-01' })])
    await flushPromises()

    const ops = wrapper.findComponent(TableYear).props('operations')
    expect(ops).toEqual([op({ id: 2, year: 2025, date: '2025-11-02' })])
  })
})
