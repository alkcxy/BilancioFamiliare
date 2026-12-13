import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import ForecastView from '../views/ForecastView.vue'
import { operationService } from '../services/operationService'
import { router } from '../router'
import { forecast } from './fixtures/forecast'

vi.mock('../services/operationService', () => ({
  operationService: {
    forecast: vi.fn(),
  },
}))

describe('ForecastView', () => {
  beforeEach(() => {
    setActivePinia(createPinia())
    vi.mocked(operationService.forecast).mockResolvedValue(forecast(false))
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
