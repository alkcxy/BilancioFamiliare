import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { reactive } from 'vue'
import { useOperationsStore } from '../stores/operations'
import MonthView from '../views/operations/MonthView.vue'
import YearView from '../views/operations/YearView.vue'
import MonthSpendingTop from '../components/MonthSpendingTop.vue'
import { operationService } from '../services/operationService'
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
    spending_limit_cap: vi.fn(() => null),
    spending_limit_amount: vi.fn(() => undefined),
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
})

describe('MonthView cards', () => {
  it('shows the month-vs-12m-average-income bar, the month spending top and the per-day chart', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Marzo 2026 vs media entrate (12 mesi)')
    // month spending 500 > avg income (1200 + 1200) / 12 = 200 -> over
    expect(wrapper.text()).toContain('Sforato')
    expect(wrapper.text()).toContain('Spese di Marzo 2026 — top per categoria')
    expect(wrapper.text()).toContain('medie giornaliere per tipologia')
    // the year cards of the home variant must not appear here
    expect(wrapper.text()).not.toContain('Top 5 per importo (anno)')
    // no doughnut per-user cards
    expect(wrapper.find('.card-header.bg-primary').exists()).toBe(false)
    wrapper.unmount()
  })

  it('loads the previous year too, to compute the trailing 12-month average income', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(MonthView, { global: { stubs } })
    await flush()
    expect(vi.mocked(operationService.year)).toHaveBeenCalledWith(2025)
    expect(vi.mocked(operationService.month)).toHaveBeenCalledWith(2026, 3)
    wrapper.unmount()
  })
})

describe('YearView cards', () => {
  it('shows the year-vs-income bar, the spending-limits bar, the per-month chart and the total balance', async () => {
    route.params = { year: '2026', month: '3' }
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Anno 2026 vs entrate 2026')
    // income 1200, spending 500 -> within budget
    expect(wrapper.text()).toContain('Entro il budget')
    expect(wrapper.text()).toContain('Limiti di spesa 2026 vs stipendio medio (12 mesi)')
    // limits: Casa avg 100 + Auto avg 500 = 600 > income/12 = 100 -> over
    expect(wrapper.text()).toContain('Sforato')
    expect(wrapper.text()).toContain('Entrate/Uscite per Mese — Anno 2026')
    expect(wrapper.text()).toContain('Saldo totale anno 2026')
    // no doughnut per-user cards
    expect(wrapper.find('.card-header.bg-primary').exists()).toBe(false)
    wrapper.unmount()
  })

  it('shows the limits card for a future year using the trailing 12-month average income, not zero', async () => {
    route.params = { year: '2027', month: '3' }
    const store = useOperationsStore()
    store.setYear(2027, [])
    vi.mocked(operationService.year).mockImplementation(async (y: number) =>
      (y === 2027 ? [] : y === 2026 ? ops2026 : ops2025) as never,
    )
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Limiti di spesa 2027 vs stipendio medio (12 mesi)')
    // trailing 12 months (gen..dic 2026) contain the March salary: 1200/12 = 100
    expect(wrapper.text()).toContain('100,00')
    // active types count toward the limits even without spending in 2027 (roof 100 + 500)
    expect(wrapper.text()).toContain('600,00')
    wrapper.unmount()
  })

  it('shows the limits card for a far future year (2028) using the current rolling window, not zero', async () => {
    route.params = { year: '2028', month: '3' }
    const store = useOperationsStore()
    store.setYear(2028, [])
    store.setYear(2027, [])
    vi.mocked(operationService.year).mockImplementation(async (y: number) =>
      (y === 2026 ? ops2026 : y === 2025 ? ops2025 : []) as never,
    )
    const wrapper = mount(YearView, { global: { stubs } })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('Limiti di spesa 2028 vs stipendio medio (12 mesi)')
    expect(wrapper.text()).toContain('100,00')
    wrapper.unmount()
  })
})

describe('MonthSpendingTop with year/month props', () => {
  it('renders only the month card for the given period and loads that year', async () => {
    const wrapper = mount(MonthSpendingTop, {
      props: { year: 2026, month: 3 },
      global: { stubs: { RouterLink: true } },
    })
    await flush()
    await wrapper.vm.$nextTick()

    expect(vi.mocked(operationService.year)).toHaveBeenCalledWith(2026)
    expect(wrapper.text()).toContain('Spese di Marzo 2026 — top per categoria')
    expect(wrapper.text()).toContain('Top 5 per importo (mese)')
    expect(wrapper.text()).not.toContain('Top 5 per importo (anno)')
    expect(wrapper.text()).not.toContain('top 5 categorie')
  })

  it('evaluates the effective roof at the end of the given month', async () => {
    // limit starts in April 2026: in March the plain roof of 100 applies, so 150 is over by 50
    const t = type(1, 'Sport', {
      spending_roof: 100,
      spending_limit: { '1': { year: 2026, month: 4, amount: 10 } },
    })
    const ops = [mk(1, { sign: '-', amount: 150, typeId: 1, t, month: 3 })]
    vi.mocked(operationService.year).mockResolvedValue(ops as never)
    const wrapper = mount(MonthSpendingTop, {
      props: { year: 2026, month: 3 },
      global: { stubs: { RouterLink: true } },
    })
    await flush()
    await wrapper.vm.$nextTick()

    expect(wrapper.text()).toContain('+50,00')
    expect(wrapper.text()).toContain('tetto 100,00')
  })
})
