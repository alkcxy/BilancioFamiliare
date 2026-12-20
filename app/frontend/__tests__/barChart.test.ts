import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount } from '@vue/test-utils'

const captured: { data?: { labels: string[]; datasets: Record<string, unknown>[] }; options?: Record<string, any> } = {}

vi.mock('vue-chartjs', () => ({
  Bar: {
    name: 'Bar',
    props: ['data', 'options'],
    template: '<div class="bar-stub" />',
    mounted(this: { data: unknown; options: Record<string, any> }) {
      captured.data = this.data as typeof captured.data
      captured.options = this.options
    },
  },
}))

import BarChart from '../components/charts/BarChart.vue'
import { axisEuro, currency } from '../utils/format'

describe('BarChart', () => {
  beforeEach(() => {
    captured.data = undefined
    captured.options = undefined
  })

  it('maps snake_case background_color from the API payload to Chart.js backgroundColor', () => {
    const data = {
      labels: ['Gen', 'Feb'],
      datasets: [{ label: 'Spesa A', data: [10, 20], background_color: '#FF6384' }],
    }
    mount(BarChart, { props: { data } })
    expect(captured.data?.datasets[0]?.backgroundColor).toBe('#FF6384')
  })

  it('keeps an explicit camelCase backgroundColor untouched', () => {
    const data = {
      labels: ['Gen'],
      datasets: [{ label: 'Spesa A', data: [10], backgroundColor: '#123456' }],
    }
    mount(BarChart, { props: { data } })
    expect(captured.data?.datasets[0]?.backgroundColor).toBe('#123456')
  })

  it('supports per-bar background_color arrays', () => {
    const data = {
      labels: ['Gen', 'Feb'],
      datasets: [{ label: 'Uscite', data: [10, 20], background_color: ['#FF6384', '#36A2EB'] }],
    }
    mount(BarChart, { props: { data } })
    expect(captured.data?.datasets[0]?.backgroundColor).toEqual(['#FF6384', '#36A2EB'])
  })
})

describe('BarChart euro axis', () => {
  it('sets a euro Y axis title and compact euro tick labels', () => {
    mount(BarChart, { props: { data: { labels: ['Gen'], datasets: [{ label: 'Uscite', data: [1500] }] } } })
    const y = captured.options?.scales?.y
    expect(y?.title?.text).toBe('Euro (€)')
    expect(y?.ticks?.callback(1500)).toBe(axisEuro(1500))
    expect(y?.ticks?.callback(1500)).toMatch(/^1[.]?500 €$/)
    expect(y?.ticks?.callback(1500)).not.toMatch(/k€|M€/)
    expect(y?.ticks?.callback(500)).toBe('500 €')
  })

  it('formats tooltip values as full euro currency', () => {
    mount(BarChart, { props: { data: { labels: ['Gen'], datasets: [{ label: 'Uscite', data: [1234.5] }] } } })
    const label = captured.options?.plugins?.tooltip?.callbacks?.label
    const text = label({ dataset: { label: 'Uscite' }, parsed: { y: 1234.5 } })
    expect(text).toBe(`Uscite: ${currency(1234.5)}`)
    expect(text).toMatch(/Uscite: 1[.]?234,50\s€/)
  })
})
