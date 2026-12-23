import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import ForecastCard from '../components/ForecastCard.vue'
import { forecast } from './fixtures/forecast'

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
    expect(detail.text()).toContain('300,00')
    await wrapper.find('tr.month-row').trigger('click')
    expect(wrapper.find('tr.detail-row').exists()).toBe(false)
  })

  it('splits the 12 months into two side-by-side tables of 6 rows', () => {
    const wrapper = mount(ForecastCard, { props: { forecast: forecast(false) } })
    const cols = wrapper.findAll('.col-lg-6')
    expect(cols).toHaveLength(2)
    expect(cols[0].findAll('tr.month-row')).toHaveLength(6)
    expect(cols[1].findAll('tr.month-row')).toHaveLength(6)
    expect(wrapper.findAll('tr.month-row')).toHaveLength(12)
  })

  it('shows the extra uncategorized entries in the month detail', async () => {
    const withExtra = forecast(false)
    withExtra.months[0].extra = {
      spending: [
        { key: 'adjustments_out', name: 'Aggiustamenti in uscita', amount: 42.5, average: 12.5, recurrence: 30 },
        { key: 'investment_out', name: 'Versamenti investimenti', amount: 225, average: 25, recurrence: 200 },
      ],
      income: [
        { key: 'adjustments_in', name: 'Aggiustamenti in entrata', amount: 5, average: 5, recurrence: 0 },
        { key: 'investment_in', name: 'Prelievi da investimenti', amount: 7.5, average: 7.5, recurrence: 0 },
      ],
    }
    const wrapper = mount(ForecastCard, { props: { forecast: withExtra } })
    await wrapper.find('tr.month-row').trigger('click')
    const detail = wrapper.find('tr.detail-row')
    expect(detail.text()).toContain('Aggiustamenti in uscita')
    expect(detail.text()).toContain('Versamenti investimenti')
    expect(detail.text()).toContain('225,00')
    expect(detail.text()).toContain('Altre entrate')
    expect(detail.text()).toContain('Prelievi da investimenti')
  })

  it('shows the empty message only when there are no exits at all', async () => {
    const noExits = forecast(false)
    noExits.months[0].by_type = []
    noExits.months[0].extra = {
      spending: [{ key: 'investment_out', name: 'Versamenti investimenti', amount: 225, average: 25, recurrence: 200 }],
      income: [],
    }
    const wrapper = mount(ForecastCard, { props: { forecast: noExits } })
    await wrapper.find('tr.month-row').trigger('click')
    const detail = wrapper.find('tr.detail-row')
    expect(detail.text()).not.toContain('Nessuna uscita prevista')
    expect(detail.text()).toContain('Versamenti investimenti')
  })
})
