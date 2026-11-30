import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import SpendingVsIncomeBar from '../components/SpendingVsIncomeBar.vue'

const byType = [
  { type_id: 1, name: 'Spesa A', amount: 900 },
  { type_id: 2, name: 'Spesa B', amount: 600 },
]

describe('SpendingVsIncomeBar', () => {
  it('renders one segment per category, scaled so the bar never exceeds max(income, spending)', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: { title: ' Ultimo mese', incomeRef: 1000, totalSpending: 1500, byType, over: true },
    })
    const segments = wrapper.findAll('.spending-segment')
    expect(segments).toHaveLength(2)
    expect(segments[0].attributes('style')).toContain('width: 60%')
    expect(segments[1].attributes('style')).toContain('width: 40%')
  })

  it('marks the 100% point inside the bar when spending exceeds the income reference', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: { title: 'Anno', incomeRef: 1000, totalSpending: 1500, byType, over: true },
    })
    const marker = wrapper.find('.spending-marker')
    expect(marker.exists()).toBe(true)
    expect(marker.attributes('style')).toContain('left: 66.6666')
  })

  it('marks the 100% point at the end of the bar when spending is below the income reference', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: { title: 'Anno', incomeRef: 1000, totalSpending: 500, byType: [{ type_id: 1, name: 'Spesa A', amount: 500 }], over: false },
    })
    expect(wrapper.find('.spending-marker').attributes('style')).toContain('left: 100%')
    expect(wrapper.findAll('.spending-segment')[0].attributes('style')).toContain('width: 50%')
  })

  it('lumps categories below 10% of total spending into an "Altro" segment', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: {
        title: 'Anno',
        incomeRef: 1000,
        totalSpending: 1000,
        byType: [
          { type_id: 1, name: 'Spesa A', amount: 950 },
          { type_id: 2, name: 'Spesa B', amount: 30 },
          { type_id: 3, name: 'Spesa C', amount: 20 },
        ],
        over: false,
      },
    })
    const segments = wrapper.findAll('.spending-segment')
    expect(segments).toHaveLength(2)
    expect(segments[0].attributes('style')).toContain('width: 95%')
    expect(segments[1].attributes('style')).toContain('width: 5%')
    expect(wrapper.text()).toContain('Altro')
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

  it('gives each category a stable and well-separated color', () => {
    const a = mount(SpendingVsIncomeBar, {
      props: { title: 'A', incomeRef: 1000, totalSpending: 900, byType: [byType[0]], over: false },
    })
    const b = mount(SpendingVsIncomeBar, {
      props: { title: 'B', incomeRef: 1000, totalSpending: 900, byType: [byType[0]], over: false },
    })
    expect(a.find('.spending-segment').attributes('style')).toContain('background-color')
    expect(a.find('.spending-segment').attributes('style')).toBe(b.find('.spending-segment').attributes('style'))

    const two = mount(SpendingVsIncomeBar, {
      props: { title: 'C', incomeRef: 1000, totalSpending: 1500, byType, over: true },
    })
    const bg = two.findAll('.spending-segment').map((s) => /background-color: ([^;]+)/.exec(s.attributes('style')!)![1])
    expect(bg[0]).not.toBe(bg[1])
    expect(bg[0]).not.toContain('hsl(0')
  })

  it('handles zero income reference without crashing', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: { title: 'Vuoto', incomeRef: 0, totalSpending: 0, byType: [], over: false },
    })
    expect(wrapper.findAll('.spending-segment')).toHaveLength(0)
    expect(wrapper.find('.spending-marker').attributes('style')).toContain('left: 100%')

    const withSpending = mount(SpendingVsIncomeBar, {
      props: { title: 'Solo spese', incomeRef: 0, totalSpending: 500, byType: [{ type_id: 1, name: 'A', amount: 500 }], over: true },
    })
    expect(withSpending.find('.spending-marker').attributes('style')).toContain('left: 0%')
    expect(withSpending.findAll('.spending-segment')[0].attributes('style')).toContain('width: 100%')
  })

  it('keeps a category at exactly 10% and lumps below it', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: {
        title: 'Boundary',
        incomeRef: 1000,
        totalSpending: 1000,
        byType: [
          { type_id: 1, name: 'Grande', amount: 900 },
          { type_id: 2, name: 'Esatta', amount: 100 },
          { type_id: 3, name: 'Sotto', amount: 0.01 },
        ],
        over: false,
      },
    })
    const segments = wrapper.findAll('.spending-segment')
    expect(segments).toHaveLength(3)
    expect(wrapper.text()).toContain('Esatta')
    expect(wrapper.text()).toContain('Altro')
    expect(wrapper.text()).not.toContain('Sotto')
  })

  it('clamps negative amounts to zero width', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: {
        title: 'Neg',
        incomeRef: 1000,
        totalSpending: 100,
        byType: [
          { type_id: 1, name: 'A', amount: 100 },
          { type_id: 2, name: 'Neg', amount: -50 },
        ],
        over: false,
      },
    })
    const styles = wrapper.findAll('.spending-segment').map((s) => s.attributes('style')!)
    expect(styles[1]).not.toContain('width: -')
  })
})

describe('tail lumping', () => {
  it('lumps only the smallest categories whose sum is about the last 10%', () => {
    const wrapper = mount(SpendingVsIncomeBar, {
      props: {
        title: 'Limiti',
        incomeRef: 1000,
        totalSpending: 1000,
        byType: [
          { type_id: 1, name: 'A', amount: 600 },
          { type_id: 2, name: 'B', amount: 250 },
          { type_id: 3, name: 'C', amount: 80 },
          { type_id: 4, name: 'D', amount: 40 },
          { type_id: 5, name: 'E', amount: 20 },
          { type_id: 6, name: 'F', amount: 10 },
        ],
        over: false,
      },
    })
    const segments = wrapper.findAll('.spending-segment')
    // coda: 10+20+40 = 70 <= 100 -> Altro 70; 80 resta da sola
    expect(segments).toHaveLength(4)
    expect(wrapper.text()).toContain('C')
    expect(wrapper.text()).toContain('Altro')
    expect(wrapper.text()).not.toContain('F')
    const altro = wrapper.findAll('.spending-segment')[3]
    expect(altro.attributes('style')).toContain('width: 7%')
  })
})
