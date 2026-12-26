import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import RecurrenceDatePreview from '../components/RecurrenceDatePreview.vue'

const routerLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

const PROPS = {
  dates: ['2026-07-01', '2026-08-01', '2026-09-01'],
  realized: [{ id: 99, date: '2026-06-01' }],
  suppressed: ['2026-10-01'],
}

function mountPreview(extra: Record<string, unknown> = {}) {
  return mount(RecurrenceDatePreview, {
    props: { ...PROPS, ...extra },
    global: { stubs: { RouterLink: routerLinkStub } },
  })
}

describe('RecurrenceDatePreview', () => {
  it('renders the form preview: date badges with exclude buttons, created links, excluded dates with restore', () => {
    const wrapper = mountPreview()
    expect(wrapper.text()).toContain('Anteprima date')
    const badges = wrapper.findAll('span.badge.text-bg-secondary')
    expect(badges).toHaveLength(3)
    expect(wrapper.findAll('button.btn-close')).toHaveLength(3)

    expect(wrapper.text()).toContain('Operazioni già create:')
    const created = wrapper.find('a.badge, .badge a')
    expect(created.attributes('href')).toBe('/operations/99')

    expect(wrapper.text()).toContain('1 data esclusa:')
    const removed = wrapper.find('span.badge.text-bg-light.text-decoration-line-through')
    expect(removed.exists()).toBe(true)
    expect(removed.find('button').exists()).toBe(true)
  })

  it('emits suppress with the iso date when the exclude button is clicked', async () => {
    const wrapper = mountPreview()
    await wrapper.findAll('button.btn-close')[1].trigger('click')
    expect(wrapper.emitted('suppress')).toEqual([['2026-08-01']])
  })

  it('emits unsuppress with the iso date when the restore button is clicked', async () => {
    const wrapper = mountPreview()
    await wrapper.find('span.badge.text-bg-light button').trigger('click')
    expect(wrapper.emitted('unsuppress')).toEqual([['2026-10-01']])
  })

  it('caps the badges at the limit and shows the +N altre note', () => {
    const dates = Array.from({ length: 15 }, (_, i) => `2026-07-${String(i + 1).padStart(2, '0')}`)
    const wrapper = mountPreview({ dates })
    expect(wrapper.findAll('span.badge.text-bg-secondary')).toHaveLength(12)
    expect(wrapper.text()).toContain('+ 3 altre')
  })

  it('uses the custom label, realized label and realized link when passed', () => {
    const wrapper = mountPreview({
      label: 'Date previste',
      realizedLabel: 'Trasferimenti già creati:',
      realizedLink: (id: number) => `/transfers/${id}/edit`,
    })
    expect(wrapper.text()).toContain('Date previste')
    expect(wrapper.text()).toContain('Trasferimenti già creati:')
    expect(wrapper.find('.badge a').attributes('href')).toBe('/transfers/99/edit')
  })

  it('shows the plural note for multiple excluded dates', () => {
    const wrapper = mountPreview({ suppressed: ['2026-10-01', '2026-11-01'] })
    expect(wrapper.text()).toContain('2 date escluse:')
  })
})
