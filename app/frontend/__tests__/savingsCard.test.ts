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
import type { OperationType, Type } from '../types'
import type { SavingsSummary } from '../utils/savingsVsLimits'

const route = reactive({ params: { year: '2026', month: '3' } })

vi.mock('vue-router', () => ({
  useRoute: () => route,
}))

vi.mock('../services/operationService', () => ({
  operationService: {
    year: vi.fn(),
    month: vi.fn(),
    getMax: vi.fn(),
    destroy: vi.fn(),
    spendingVsIncome: vi.fn(),
    periodSummary: vi.fn().mockResolvedValue({
      year: 2026, month: null, consolidated: false,
      spending: { income_ref: 0, total_spending: 0, over: false, by_type: [] },
      limits: { year: 2026, income_ref: 0, total_limit: 0, over: false, by_type: [] },
    }),
    spending_limit_cap: vi.fn(() => null),
    spending_limit_amount: vi.fn(() => undefined),
  },
}))

const casa = { id: 1, name: 'Casa', spending_roof: 100 } as unknown as Type
const auto = { id: 2, name: 'Auto', spending_roof: 500 } as unknown as Type
const sportDisabled = { id: 3, name: 'Sport', spending_roof: 1000, disabled: true } as unknown as Type

vi.mock('../services/typeService', () => ({
  typeService: {
    getList: () => Promise.resolve([casa, auto, sportDisabled] as never),
  },
}))

const pad2 = (n: number) => String(n).padStart(2, '0')

function mk(id: number, opts: { sign?: '+' | '-'; amount?: number; typeId?: number; t?: OperationType; year?: number; month?: number }) {
  const { sign = '-', amount = 100, typeId = 1, t = { id: typeId, name: `Cat${typeId}` } as OperationType, year = 2026, month = 3 } = opts
  return op({ id, sign, amount, type_id: typeId, type: t, year, month, day: 10, date: `${year}-${pad2(month)}-10` })
}

const stipendio = { id: 9, name: 'Stipendio', income: true } as unknown as OperationType

const ops2026 = [
  mk(1, { sign: '+', amount: 1200, typeId: 9, t: stipendio }),
  mk(2, { sign: '-', amount: 300, typeId: 1, t: casa }),
  mk(3, { sign: '-', amount: 200, typeId: 2, t: auto }),
]
const ops2025 = [mk(50, { sign: '+', amount: 1200, typeId: 9, t: stipendio, year: 2025, month: 5 })]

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
  vi.mocked(operationService.month).mockResolvedValue(ops2026.filter((o) => o.month === 3) as never)
  vi.mocked(operationService.getMax).mockResolvedValue([{ year: 2026, max: 3 }, { year: 2025, max: 1 }] as never)
  vi.mocked(operationService.spendingVsIncome).mockResolvedValue({
    avg_monthly_income_12m: 100,
    current_month: { year: 2026, month: 12, income_ref: 100, total_spending: 500, over: true, by_type: [] },
    current_year: { year: 2026, income: 1200, total_spending: 500, over: false, by_type: [] },
    limits: { year: 2026, income_ref: 100, total_limit: 600, over: true, by_type: [] },
    current_year_by_user: [],
  } as never)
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
    // yearly limits: Casa 1200 (saved 900), Auto 6000 (saved 5800); Sport disabled excluded
    expect(card.text()).toContain('Auto')
    expect(card.text()).toContain('5800,00')
    expect(card.text()).toContain('Casa')
    expect(card.text()).toContain('900,00')
    expect(card.text()).not.toContain('Sport')
    // footer: totalLimit 7200 - spent 500 = +6700
    expect(card.text()).toContain('6700,00')
    expect(card.text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })

  it('shows the card for a future year with every limit fully saved', async () => {
    route.params = { year: '2027', month: '3' }
    const store = useOperationsStore()
    store.setYear(2027, [])
    vi.mocked(operationService.year).mockImplementation(async (y: number) =>
      (y === 2027 ? [] : y === 2026 ? ops2026 : ops2025) as never,
    )
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    const card = wrapper.findComponent(SavingsVsLimitsCard)
    expect(card.text()).toContain('Risparmi sui limiti di spesa 2027')
    // Casa 1200 + Auto 6000 fully saved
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
    expect(card.text()).toContain('Risparmi sui limiti di spesa — Marzo 2026')
    // monthly limits: Casa 100 (spent 300 -> overspent, not listed), Auto 500 (spent 200 -> saved 300)
    expect(card.text()).toContain('Auto')
    expect(card.text()).toContain('300,00')
    expect(card.text()).not.toContain('Casa')
    // footer: totalLimit 600 - spent 500 = +100
    expect(card.text()).toContain('100,00')
    expect(card.text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })
})

describe('HomeView savings cards', () => {
  it('shows the current-year and current-month savings cards', async () => {
    const cm = new Date().getMonth() + 1
    // extra spending in the current month: Casa 50 (limit 100), Auto 450 (limit 500)
    const currentMonthOps = [
      mk(10, { amount: 50, typeId: 1, t: casa, month: cm }),
      mk(11, { amount: 450, typeId: 2, t: auto, month: cm }),
    ]
    const all2026 = [...ops2026, ...currentMonthOps]
    const store = useOperationsStore()
    store.setYear(2026, all2026)
    vi.mocked(operationService.year).mockImplementation(async (y: number) => (y === 2026 ? all2026 : ops2025) as never)

    const wrapper = mount(HomeView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    const cards = wrapper.findAllComponents(SavingsVsLimitsCard)
    expect(cards.length).toBe(2)
    // year card: Auto 6000 - (200 + 450) = 5350 saved, Casa 1200 - (300 + 50) = 850
    expect(cards[0].text()).toContain('Risparmi sui limiti di spesa 2026')
    expect(cards[0].text()).toContain('5350,00')
    expect(cards[0].text()).toContain('850,00')
    // variance: 7200 - (350 + 650) = 6200
    expect(cards[0].text()).toContain('6200,00')
    expect(cards[0].text()).toContain('Sotto i limiti')
    // month card: current month, limits 100 + 500
    expect(cards[1].text()).toContain(`Risparmi sui limiti di spesa — ${MONTHS[cm - 1].name} 2026`)
    expect(cards[1].text()).toContain('Sotto i limiti')
    wrapper.unmount()
  })
})

describe('SavingsVsLimitsCard', () => {
  const base: SavingsSummary = {
    rows: [
      { type_id: 2, name: 'Auto', limit: 500, spent: 200, saved: 300, pct: 60 },
      { type_id: 1, name: 'Casa', limit: 100, spent: 80, saved: 20, pct: 20 },
    ],
    altro: null,
    totalLimit: 600,
    totalSpent: 280,
    variance: 320,
    over: false,
  }

  it('renders rows, percentages and the positive variance footer', () => {
    const wrapper = mount(SavingsVsLimitsCard, { props: { title: 'Risparmi sui limiti di spesa 2026', summary: base } })
    expect(wrapper.text()).toContain('Risparmi sui limiti di spesa 2026')
    expect(wrapper.text()).toContain('Auto')
    expect(wrapper.text()).toContain('300,00')
    expect(wrapper.text()).toContain('60%')
    expect(wrapper.text()).toContain('Casa')
    expect(wrapper.text()).toContain('Sotto i limiti')
    expect(wrapper.text()).toContain('+320,00')
  })

  it('renders the Altro row lumping the tail and a negative variance as over', () => {
    const summary: SavingsSummary = {
      ...base,
      rows: [base.rows[0]],
      altro: { type_id: -1, name: 'Altro', limit: 100, spent: 80, saved: 20, pct: 20 },
      totalLimit: 700,
      totalSpent: 800,
      variance: -100,
      over: true,
    }
    const wrapper = mount(SavingsVsLimitsCard, { props: { title: 'T', summary } })
    expect(wrapper.text()).toContain('Altro')
    expect(wrapper.text()).toContain('Oltre i limiti')
    expect(wrapper.text()).toContain('−100,00')
  })

  it('shows an empty-state message when no category saved', () => {
    const summary: SavingsSummary = { rows: [], altro: null, totalLimit: 600, totalSpent: 700, variance: -100, over: true }
    const wrapper = mount(SavingsVsLimitsCard, { props: { title: 'T', summary } })
    expect(wrapper.text()).toContain('Nessuna categoria ha risparmiato sul limite nel periodo')
    expect(wrapper.text()).toContain('Oltre i limiti')
  })
})
