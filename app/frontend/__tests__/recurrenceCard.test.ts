import { describe, it, expect } from 'vitest'
import { mount } from '@vue/test-utils'
import RecurrenceCard from '../components/RecurrenceCard.vue'

const routerLinkStub = { props: ['to'], template: '<a :href="to"><slot /></a>' }

const GROUP = {
  master_id: 10,
  master_date: '2026-01-01',
  siblings: [{ id: 99, date: '2026-06-01', amount: 800, sign: '-' as const }],
  planned: [{ date: '2026-07-01', amount: 800, sign: '-' as const }],
  suppressed: ['2026-08-01'],
}

function mountCard(currentId: number, basePath = '/operations') {
  return mount(RecurrenceCard, {
    props: { recurrence: GROUP, basePath, currentId },
    global: { stubs: { RouterLink: routerLinkStub } },
  })
}

describe('RecurrenceCard', () => {
  it('renders the detail template: created occurrences as links, planned and removed dates as badges', () => {
    const wrapper = mountCard(10)
    expect(wrapper.text()).toContain('Ricorrenza')
    expect(wrapper.text()).toContain('Occorrenze create:')
    expect(wrapper.text()).toContain('Prossime occorrenze previste')
    expect(wrapper.text()).toContain('Date rimosse:')

    const created = wrapper.findAll('a.badge.text-bg-success')
    expect(created).toHaveLength(1)
    expect(created[0].attributes('href')).toBe('/operations/99')

    const planned = wrapper.findAll('span.badge.text-bg-secondary')
    expect(planned).toHaveLength(1)

    const removed = wrapper.findAll('span.badge.text-bg-light.text-decoration-line-through')
    expect(removed).toHaveLength(1)
  })

  it('hides the master link when viewing the master itself', () => {
    const wrapper = mountCard(10)
    expect(wrapper.text()).not.toContain('Creato da:')
  })

  it('shows the master link when viewing a realized child', () => {
    const wrapper = mountCard(99)
    expect(wrapper.text()).toContain('Creato da:')
    const links = wrapper.findAll('a.badge.text-bg-success')
    expect(links.map((l) => l.attributes('href'))).toContain('/operations/10')
  })

  it('uses the base path of the facade', () => {
    const wrapper = mountCard(99, '/transfers')
    const links = wrapper.findAll('a.badge.text-bg-success')
    expect(links.map((l) => l.attributes('href'))).toContain('/transfers/10')
    expect(links.map((l) => l.attributes('href'))).toContain('/transfers/99')
  })

  it('renders no occurrence sections when the group is empty', () => {
    const wrapper = mount(RecurrenceCard, {
      props: {
        recurrence: { master_id: 10, master_date: '2026-01-01', siblings: [], planned: [], suppressed: [] },
        basePath: '/operations',
        currentId: 10,
      },
      global: { stubs: { RouterLink: routerLinkStub } },
    })
    expect(wrapper.text()).toContain('Ricorrenza')
    expect(wrapper.text()).not.toContain('Occorrenze create:')
    expect(wrapper.text()).not.toContain('Prossime occorrenze previste')
    expect(wrapper.text()).not.toContain('Date rimosse:')
  })
})
