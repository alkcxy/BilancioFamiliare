import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import SpendingVsIncomeBar from '../components/SpendingVsIncomeBar.vue'

const byType = [
  { type_id: 1, name: 'Spesa A', amount: 900 },
  { type_id: 2, name: 'Spesa B', amount: 600 },
]

describe('SpendingVsIncomeBar', () => {
  it('renders one segment per category with width proportional to amount over the income reference', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: { title: ' Ultimo mese', incomeRef: 1000, totalSpending: 1500, byType, over: true },
    })
    const segments = wrapper.findAll('.spending-segment')
    expect(segments).toHaveLength(2)
    expect(segments[0].attributes('style')).toContain('width: 90%')
    expect(segments[1].attributes('style')).toContain('width: 60%')
  })

  it('marks the 100% point (the income reference) on the bar', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: { title: 'Anno', incomeRef: 1000, totalSpending: 500, byType: [byType[0]], over: false },
    })
    const marker = wrapper.find('.spending-marker')
    expect(marker.exists()).toBe(true)
    expect(marker.attributes('style')).toContain('left: 100%')
  })

  it('flags the bar as over when spending exceeds the income reference', () => {
    const over = mount(SpendingVsIncomeBar, {
      props: { title: 'Anno', incomeRef: 1000, totalSpending: 1500, byType, over: true },
    })
    expect(over.find('.spending-bar').classes()).toContain('over')

    const under = mount(SpendingVsIncomeBar, {
      props: { title: 'Anno', incomeRef: 1000, totalSpending: 500, byType: [byType[0]], over: false },
    })
    expect(under.find('.spending-bar').classes()).not.toContain('over')
  })

  it('gives each category a stable color', () => {
    const a = mount(SpendingVsIncomeBar, {
      props: { title: 'A', incomeRef: 1000, totalSpending: 900, byType: [byType[0]], over: false },
    })
    const b = mount(SpendingVsIncomeBar, {
      props: { title: 'B', incomeRef: 1000, totalSpending: 900, byType: [byType[0]], over: false },
    })
    expect(a.find('.spending-segment').attributes('style')).toContain('background-color')
    expect(a.find('.spending-segment').attributes('style')).toBe(b.find('.spending-segment').attributes('style'))
  })
})
