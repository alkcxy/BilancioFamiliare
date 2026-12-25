import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { reactive } from 'vue'
import { useOperationsStore } from '../stores/operations'
import MonthView from '../views/operations/MonthView.vue'
import YearView from '../views/operations/YearView.vue'
import MonthSpendingTop from '../components/MonthSpendingTop.vue'
import { operationService } from '../services/operationService'
import type { PeriodSummary } from '../types'
import { op } from './fixtures/operation'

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
    realize: vi.fn().mockResolvedValue({}),
    suppress: vi.fn().mockResolvedValue({ operation_id: 1, suppressed: [] }),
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
  typeService: {
    getList: () =>
      Promise.resolve([
        { id: 1, name: 'Casa', spending_roof: 100 },
        { id: 2, name: 'Auto', spending_roof: 500 },
      ] as never),
  },
}))

const pad2 = (n: number) => String(n).padStart(2, '0')

function type(id: number, name: string, extra: Record<string, unknown> = {}) {
  return { id, name, ...extra } as never
}

function mk(id: number, opts: { sign?: '+' | '-'; amount?: number; typeId?: number; t?: ReturnType<typeof type>; year?: number; month?: number; day?: number }) {
  const { sign = '-', amount = 100, typeId = 1, t = type(typeId, `Cat${typeId}`), year = 2026, month = 3, day = 10 } = opts
  return op({ id, sign, amount, type_id: typeId, type: t, year, month, day, date: `${year}-${pad2(month)}-${pad2(day)}` })
}

const STIPENDIO = type(9, 'Stipendio')

const ops2026 = [
  mk(1, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, month: 3 }),
  mk(2, { sign: '-', amount: 300, typeId: 1, t: type(1, 'Casa', { spending_roof: 100 }), month: 3 }),
  mk(3, { sign: '-', amount: 200, typeId: 2, t: type(2, 'Auto', { spending_roof: 500 }), month: 3, day: 12 }),
]
const ops2025 = [mk(50, { sign: '+', amount: 1200, typeId: 9, t: STIPENDIO, year: 2025, month: 5 })]

const savingsEmpty = { rows: [], altro: null, total_limit: 0, total_spent: 0, variance: 0, over: false }

const summary2026: PeriodSummary = {
  year: 2026,
  month: 3,
  consolidated: false,
  spending: {
    income_ref: 200,
    total_spending: 500,
    over: true,
    by_type: [
      { type_id: 1, name: 'Casa', amount: 300 },
      { type_id: 2, name: 'Auto', amount: 200 },
    ],
    planned_total: 0,
    planned_by_type: [],
    planned: [],
  },
  limits: {
    year: 2026,
    income_ref: 200,
    total_limit: 600,
    over: true,
    by_type: [
      { type_id: 2, name: 'Auto', amount: 500 },
      { type_id: 1, name: 'Casa', amount: 100 },
    ],
  },
  savings: savingsEmpty,
  spending_top: {
    month: {
      top_absolute: [
        { type_id: 1, type_name: 'Casa', total: 300, year_avg: 25, roof: 100, base: 100, over_amount: 200, over_pct: 200, roof_from: null, disabled: false },
      ],
      top_over_amount: [],
      top_over_pct: [],
    },
    year: {
      top_absolute: [
        { type_id: 1, type_name: 'Casa', total: 300, year_avg: 25, roof: 100, base: 1200, over_amount: null, over_pct: null, roof_from: null, disabled: false },
      ],
      top_over_amount: [],
      top_over_pct: [],
    },
    year_with_roof: [],
    year_no_roof: [],
  },
  income_by_user: [],
}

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
  vi.mocked(operationService.periodSummary).mockResolvedValue(summary2026 as never)
})

describe('MonthView cards', () => {
  it('shows the month spending card from the backend summary, the month spending top and the per-day chart', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.periodSummary)).toHaveBeenCalledWith(2026, 3)
    expect(wrapper.text()).toContain('Marzo 2026 vs media entrate (12 mesi)')
    // month spending 500 > income ref 200 -> over
    expect(wrapper.text()).toContain('Sforato')
    expect(wrapper.text()).toContain('Spese di Marzo 2026 — top per categoria')
    expect(wrapper.text()).toContain('Top 5 per importo (mese)')
    expect(wrapper.text()).toContain('Casa')
    // no per-day bar charts on the month page
    expect(wrapper.text()).not.toContain('medie giornaliere per tipologia')
    // the year cards of the home variant must not appear here
    expect(wrapper.text()).not.toContain('Top 5 per importo (anno)')
    // no doughnut per-user cards
    expect(wrapper.find('.card-header.bg-primary').exists()).toBe(false)
    wrapper.unmount()
  })

  it('uses the year average title for a consolidated year', async () => {
    route.params = { year: '2025', month: '5' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({ ...summary2026, year: 2025, month: 5, consolidated: true } as never)
    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.periodSummary)).toHaveBeenCalledWith(2025, 5)
    expect(wrapper.text()).toContain('Maggio 2025 vs media entrate 2025')
    wrapper.unmount()
  })

  it('loads only the viewed year from the store (cards come from the backend summary)', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    expect(vi.mocked(operationService.year)).toHaveBeenCalledWith(2026)
    expect(vi.mocked(operationService.year)).not.toHaveBeenCalledWith(2025)
    expect(vi.mocked(operationService.month)).toHaveBeenCalledWith(2026, 3)
    wrapper.unmount()
  })

  it('confirming a planned occurrence refetches the year so the planned row disappears', async () => {
    route.params = { year: '2026', month: '3' }
    const store = useOperationsStore()
    const planned = op({ id: null as unknown as number, planned: true, master_id: 1, date: '2026-03-15', year: 2026, month: 3, day: 15, amount: 800 })
    const withPlanned = [...ops2026, planned] as never[]
    store.setYear(2026, withPlanned as never)
    let yearCalls = 0
    vi.mocked(operationService.year).mockImplementation(async (y: number) => {
      yearCalls++
      // the server no longer projects the confirmed date as planned
      const ops = y === 2026 ? (yearCalls === 1 ? withPlanned : ops2026) : ops2025
      if (y === 2026) store.setYear(2026, ops as never)
      return ops as never
    })
    vi.mocked(operationService.month).mockImplementation(async (y: number, m: number) =>
      (store.byYear.get(y) ?? []).filter((o) => o.month === m) as never,
    )
    vi.mocked(operationService.realize).mockResolvedValue(op({ id: 500, date: '2026-03-15' }))

    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()
    expect(wrapper.text()).toContain('prevista')

    const btn = wrapper.find('button[title="Conferma come operazione reale"]')
    expect(btn.exists()).toBe(true)
    await btn.trigger('click')
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.realize)).toHaveBeenCalledWith(1, '2026-03-15')
    expect(yearCalls).toBeGreaterThanOrEqual(2)
    expect(wrapper.text()).not.toContain('prevista')
    wrapper.unmount()
  })

  it('a planned row has an edit link and a delete button; suppress removes the planned row', async () => {
    route.params = { year: '2026', month: '3' }
    vi.stubGlobal('confirm', () => true)
    const store = useOperationsStore()
    const planned = op({ id: null as unknown as number, planned: true, master_id: 1, rule_id: 7, date: '2026-03-15', year: 2026, month: 3, day: 15, amount: 800 })
    const withPlanned = [...ops2026, planned] as never[]
    store.setYear(2026, withPlanned as never)
    let yearCalls = 0
    vi.mocked(operationService.year).mockImplementation(async (y: number) => {
      yearCalls++
      const ops = y === 2026 ? (yearCalls === 1 ? withPlanned : ops2026) : ops2025
      if (y === 2026) store.setYear(2026, ops as never)
      return ops as never
    })
    vi.mocked(operationService.month).mockImplementation(async (y: number, m: number) =>
      (store.byYear.get(y) ?? []).filter((o) => o.month === m) as never,
    )

    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    const editLinks = wrapper.findAll('router-link-stub').map((w) => w.attributes('to') ?? '')
    expect(editLinks.some((to) => to.includes('/operations/new?from_planned=1&date=2026-03-15'))).toBe(true)
    expect(editLinks.some((to) => to.includes('/recurrences/7/edit'))).toBe(true)

    const delBtn = wrapper.find('button[title="Elimina questa occorrenza prevista"]')
    expect(delBtn.exists()).toBe(true)
    await delBtn.trigger('click')
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.suppress)).toHaveBeenCalledWith(1, '2026-03-15')
    expect(wrapper.text()).not.toContain('prevista')
    wrapper.unmount()
    vi.unstubAllGlobals()
  })
})

describe('YearView cards', () => {
  it('shows the year spending card and the limits card from the backend summary, plus chart and total balance', async () => {
    route.params = { year: '2026', month: '3' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({
      ...summary2026,
      month: null,
      spending: { ...summary2026.spending, over: false },
    } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.periodSummary)).toHaveBeenCalledWith(2026)
    expect(wrapper.text()).toContain('Anno 2026 vs entrate 2026')
    // income 1200, spending 500 -> within budget (over: false in the summary)
    expect(wrapper.text()).toContain('Entro il budget')
    expect(wrapper.text()).toContain('Limiti di spesa 2026 vs stipendio medio (12 mesi)')
    // limits 600 > income ref 200 -> over
    expect(wrapper.text()).toContain('Sforato')
    expect(wrapper.text()).toContain('Entrate/Uscite per Mese — Anno 2026')
    expect(wrapper.text()).toContain('Saldo totale anno 2026')
    // no doughnut per-user cards
    expect(wrapper.find('.card-header.bg-primary').exists()).toBe(false)
    wrapper.unmount()
  })

  it('shows the limits card for a future year with the trailing 12-month income ref from the backend', async () => {
    route.params = { year: '2027', month: '3' }
    const store = useOperationsStore()
    store.setYear(2027, [])
    vi.mocked(operationService.year).mockImplementation(async (y: number) =>
      (y === 2027 ? [] : y === 2026 ? ops2026 : ops2025) as never,
    )
    vi.mocked(operationService.periodSummary).mockResolvedValue({
      ...summary2026,
      year: 2027,
      month: null,
      spending: { income_ref: 0, total_spending: 0, over: false, by_type: [], planned_total: 0, planned_by_type: [], planned: [] },
      limits: { year: 2027, income_ref: 100, total_limit: 600, over: true, by_type: summary2026.limits.by_type },
    } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.periodSummary)).toHaveBeenCalledWith(2027)
    expect(wrapper.text()).toContain('Limiti di spesa 2027 vs stipendio medio (12 mesi)')
    expect(wrapper.text()).toContain('100,00')
    // active types count toward the limits even without spending in 2027 (roof 100 + 500)
    expect(wrapper.text()).toContain('600,00')
    wrapper.unmount()
  })

  it('uses the year average title for the limits card of a consolidated year', async () => {
    route.params = { year: '2025', month: '3' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({ ...summary2026, year: 2025, month: null, consolidated: true } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Limiti di spesa 2025 vs stipendio medio 2025')
    wrapper.unmount()
  })

  it('reloads the backend summary when a live cable update changes maxByYear', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    expect(vi.mocked(operationService.periodSummary)).toHaveBeenCalledTimes(1)

    const store = useOperationsStore()
    store.setMax([{ year: 2026, max: 99 }, { year: 2025, max: 1 }])
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.periodSummary)).toHaveBeenCalledTimes(2)
    expect(vi.mocked(operationService.chartData)).toHaveBeenCalledTimes(2)
    wrapper.unmount()
  })

  it('shows the year spending top card and not the month one', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Anno 2026 — top per categoria')
    expect(wrapper.text()).toContain('Top 5 per importo (anno)')
    expect(wrapper.text()).toContain('Casa')
    expect(wrapper.text()).not.toContain('Top 5 per importo (mese)')
    wrapper.unmount()
  })
})

describe('YearView income by user cards', () => {
  const incomeByUser = [
    { user_id: 2, name: 'User Two', amount: 3500 },
    { user_id: 1, name: 'User One', amount: 1000 },
  ]

  it('shows one card per user with the page year in the title, from summary.income_by_user', async () => {
    route.params = { year: '2026', month: '3' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({
      ...summary2026,
      month: null,
      income_by_user: incomeByUser,
    } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Entrate 2026 — User Two')
    expect(wrapper.text()).toContain('Entrate 2026 — User One')
    expect(wrapper.text()).toContain('3500,00')
    expect(wrapper.text()).toContain('1000,00')
    wrapper.unmount()
  })

  it('uses the viewed year in the card title on a past year page', async () => {
    route.params = { year: '2025', month: '3' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({
      ...summary2026,
      year: 2025,
      month: null,
      consolidated: true,
      income_by_user: incomeByUser,
    } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Entrate 2025 — User Two')
    expect(wrapper.text()).toContain('Entrate 2025 — User One')
    wrapper.unmount()
  })

  it('renders no income card when income_by_user is empty', async () => {
    route.params = { year: '2026', month: '3' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({
      ...summary2026,
      month: null,
      income_by_user: [],
    } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).not.toContain('Entrate 2026 —')
    wrapper.unmount()
  })

  it('falls back to a dash when the user name is null', async () => {
    route.params = { year: '2026', month: '3' }
    vi.mocked(operationService.periodSummary).mockResolvedValue({
      ...summary2026,
      month: null,
      income_by_user: [{ user_id: 1, name: null, amount: 1200 }],
    } as never)
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Entrate 2026 — —')
    wrapper.unmount()
  })
})

describe('MonthSpendingTop (presentational)', () => {
  const monthTop = {
    top_absolute: [
      { type_id: 1, type_name: 'Sport', total: 150, year_avg: 12.5, roof: 100, base: 100, over_amount: 50, over_pct: 50, roof_from: null, disabled: false },
    ],
    top_over_amount: [
      { type_id: 1, type_name: 'Sport', total: 150, year_avg: 12.5, roof: 100, base: 100, over_amount: 50, over_pct: 50, roof_from: null, disabled: false },
    ],
    top_over_pct: [
      { type_id: 1, type_name: 'Sport', total: 150, year_avg: 12.5, roof: 100, base: 100, over_amount: 50, over_pct: 50, roof_from: null, disabled: false },
    ],
  }

  it('renders only the month card when only monthTop is given', async () => {
    const wrapper = mount(MonthSpendingTop, {
      props: { year: 2026, month: 3, monthTop },
      global: { stubs: { RouterLink: true } },
    })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Spese di Marzo 2026 — top per categoria')
    expect(wrapper.text()).toContain('Top 5 per importo (mese)')
    expect(wrapper.text()).toContain('+50,00')
    expect(wrapper.text()).toContain('tetto 100,00')
    expect(wrapper.text()).not.toContain('Top 5 per importo (anno)')
    expect(wrapper.text()).not.toContain('top 5 categorie')
    wrapper.unmount()
  })

  it('renders the year cards when only yearTop is given and loads year ops for the modal', async () => {
    const ops = [mk(1, { sign: '-', amount: 150, typeId: 1, t: type(1, 'Sport'), month: 3 })]
    vi.mocked(operationService.year).mockResolvedValue(ops as never)
    const wrapper = mount(MonthSpendingTop, {
      props: {
        year: 2026,
        yearTop: monthTop,
        yearWithRoof: [monthTop.top_absolute[0]],
        yearNoRoof: [],
      },
      global: { stubs: { RouterLink: true } },
    })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Anno 2026 — top per categoria')
    expect(wrapper.text()).toContain('Top 5 per importo (anno)')
    expect(wrapper.text()).not.toContain('Top 5 per importo (mese)')

    // the detail modal loads the raw year operations on demand
    await wrapper.find('button.btn-link').trigger('click')
    await flush()
    expect(vi.mocked(operationService.year)).toHaveBeenCalledWith(2026)
    expect(wrapper.text()).toContain('operazioni 2026 (1)')
    wrapper.unmount()
  })
})
