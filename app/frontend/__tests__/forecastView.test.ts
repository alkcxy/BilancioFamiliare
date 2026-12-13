import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import ForecastView from '../views/ForecastView.vue'
import { operationService } from '../services/operationService'
import { router } from '../router'
import type { Forecast } from '../types'

vi.mock('../services/operationService', () => ({
  operationService: {
    forecast: vi.fn(),
  },
}))

function forecast(): Forecast {
  return {
    today: '2026-06-15',
    avg_monthly_income_12m: 1200,
    avg_monthly_income_forecast: 1200,
    income_forecast_12m: 14400,
    months: Array.from({ length: 12 }, (_, i) => ({
      year: 2026,
      month: ((5 + i) % 12) + 1,
      total: 1100,
      recurrences: 800,
      averages: 300,
      by_type: [{ type_id: 1, name: 'Affitto', amount: 1100, average: 300, recurrence: 800 }],
      income: 1200,
      income_recurrences: 0,
      income_averages: 1200,
      balance: 100,
      over: false,
    })),
    total_forecast_12m: 13200,
    avg_monthly_forecast: 1100,
    balance_12m: 1200,
    over: false,
  }
}

describe('ForecastView', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.mocked(operationService.forecast).mockResolvedValue(forecast())
  })

  it('is reachable at /forecast', () => {
    const route = router.resolve('/forecast')
    expect(route.name).toBe('forecast')
  })

  it('loads the forecast and renders the card', async () => {
    const wrapper = mount(ForecastView, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    expect(operationService.forecast).toHaveBeenCalled()
    expect(wrapper.text()).toContain('Previsione')
    expect(wrapper.text()).toContain('Avanzo previsto su 12 mesi')
    expect(wrapper.findAll('tbody tr.month-row')).toHaveLength(12)
  })

  it('shows a warning when the forecast request fails', async () => {
    vi.mocked(operationService.forecast).mockRejectedValue(new Error('boom'))
    const wrapper = mount(ForecastView, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    expect(wrapper.text()).toContain('Impossibile caricare la previsione')
  })
})
