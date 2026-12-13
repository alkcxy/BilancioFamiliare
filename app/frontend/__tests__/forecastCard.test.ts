import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import ForecastCard from '../components/ForecastCard.vue'
import type { Forecast } from '../types'

function forecast(over: boolean): Forecast {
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
      by_type: [{ type_id: 1, name: 'Affitto', amount: 800, average: 0, recurrence: 800 }],
      income: 1200,
      income_recurrences: 0,
      income_averages: 1200,
      balance: 100,
      over: false,
    })),
    total_forecast_12m: 13200,
    avg_monthly_forecast: 1100,
    balance_12m: over ? -1200 : 1200,
    over,
  }
}

describe('ForecastCard', () => {
  it('renders 12 month rows and the 12-month balance as avanzo when not over', () => {
    const wrapper = mount(ForecastCard, { props: { forecast: forecast(false) } })
    expect(wrapper.findAll('tbody tr')).toHaveLength(12)
    expect(wrapper.text()).toContain('Avanzo previsto su 12 mesi')
    expect(wrapper.find('.summary').classes()).toContain('text-success')
  })

  it('marks the summary as disavanzo when the forecast is over the income', () => {
    const wrapper = mount(ForecastCard, { props: { forecast: forecast(true) } })
    expect(wrapper.text()).toContain('Disavanzo previsto su 12 mesi')
    expect(wrapper.find('.summary').classes()).toContain('text-danger')
  })

  it('explains how the forecast is computed and shows per-month income', () => {
    const wrapper = mount(ForecastCard, { props: { forecast: forecast(false) } })
    expect(wrapper.text()).toContain('Come si calcola')
    expect(wrapper.text()).toContain('entrate = ricorrenze attive + media storica')
    const firstRow = wrapper.find('tbody tr')
    expect(firstRow.text()).toContain('1200,00')
  })

  it('expands a month row to show the per-category recurrence vs average split', async () => {
    const wrapper = mount(ForecastCard, { props: { forecast: forecast(false) } })
    expect(wrapper.findAll('tbody tr')).toHaveLength(12)
    await wrapper.find('tr.month-row').trigger('click')
    expect(wrapper.findAll('tr.month-row')).toHaveLength(12)
    const detail = wrapper.find('tr.detail-row')
    expect(detail.exists()).toBe(true)
    expect(detail.text()).toContain('Categoria')
    expect(detail.text()).toContain('Affitto')
    expect(detail.text()).toContain('800,00')
    expect(detail.text()).toContain('0,00')
    await wrapper.find('tr.month-row').trigger('click')
    expect(wrapper.find('tr.detail-row').exists()).toBe(false)
  })

  it('keeps the monthly detail collapsed until the toggle is clicked', async () => {
    const wrapper = mount(ForecastCard, { props: { forecast: forecast(false) } })
    const collapse = wrapper.find('.collapse')
    expect(collapse.classes()).not.toContain('show')
    await wrapper.find('.card-header button').trigger('click')
    expect(wrapper.find('.collapse').classes()).toContain('show')
    await wrapper.find('.card-header button').trigger('click')
    expect(wrapper.find('.collapse').classes()).not.toContain('show')
  })
})
