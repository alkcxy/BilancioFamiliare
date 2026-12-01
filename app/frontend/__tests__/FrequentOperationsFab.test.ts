import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises, RouterLinkStub } from '@vue/test-utils'
import FrequentOperationsFab from '../components/FrequentOperationsFab.vue'
import { op } from './fixtures/operation'
import type { Operation } from '../types'

const mocks = vi.hoisted(() => ({
  year: vi.fn(),
}))

vi.mock('../services/operationService', () => ({
  operationService: { year: mocks.year },
}))

function opsFixture(): Operation[] {
  const lidl = { id: 1, name: 'Alimentari' }
  const stipendio = { id: 2, name: 'Stipendio' }
  return [
    op({ id: 1, sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', type: lidl, date: '2026-01-05' }),
    op({ id: 2, sign: '-', type_id: 1, user_id: 1, amount: 25, note: 'Lidl', type: lidl, date: '2026-02-05' }),
    op({ id: 3, sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', type: lidl, date: '2026-03-05' }),
    op({ id: 4, sign: '+', type_id: 2, user_id: 1, amount: 1000, note: '', type: stipendio, date: '2026-01-31' }),
    op({ id: 5, sign: '+', type_id: 2, user_id: 1, amount: 1000, note: '', type: stipendio, date: '2026-02-28' }),
    op({ id: 6, sign: '-', type_id: 3, user_id: 2, amount: 50, note: 'Extra', type: { id: 3, name: 'Extra' }, user: { id: 2, name: 'Altro' }, date: '2026-03-10' }),
  ]
}

function mountFab() {
  return mount(FrequentOperationsFab, {
    global: { stubs: { RouterLink: RouterLinkStub } },
  })
}

function chips(wrapper: ReturnType<typeof mountFab>) {
  return wrapper
    .findAllComponents(RouterLinkStub)
    .filter((l) => typeof l.props('to') === 'object' && l.props('to') !== null)
}

describe('FrequentOperationsFab', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('keeps the popover hidden by default and does not load data before the first hover', () => {
    const wrapper = mountFab()

    expect(wrapper.find('[role="dialog"]').exists()).toBe(false)
    expect(mocks.year).not.toHaveBeenCalled()

    const fab = wrapper.findComponent(RouterLinkStub)
    expect(fab.props('to')).toBe('/operations/new')
    expect(fab.text()).toBe('+')
  })

  it('loads lazily on first mouseenter and shows the shortcut chips with pre-filled query', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(mocks.year).toHaveBeenCalledTimes(1)
    expect(mocks.year).toHaveBeenCalledWith(expect.any(Number))
    expect(wrapper.find('[role="dialog"]').exists()).toBe(true)

    const links = chips(wrapper)
    expect(links).toHaveLength(3)
    // Alimentari groups 3 occurrences (amounts 10/25/10) into one chip: most recent wins
    expect(links[0].props('to')).toEqual({
      path: '/operations/new',
      query: { type_id: 1, sign: '-', user_id: 1, amount: 10, note: 'Lidl' },
    })
    expect(links[1].props('to')).toEqual({
      path: '/operations/new',
      query: { type_id: 2, sign: '+', user_id: 1, amount: 1000, note: '' },
    })
    expect(links[2].props('to')).toEqual({
      path: '/operations/new',
      query: { type_id: 3, sign: '-', user_id: 2, amount: 50, note: 'Extra' },
    })
    expect(wrapper.text()).toContain('3×')
  })

  it('hides the popover on mouseleave and does not reload on the next hover', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()
    await wrapper.trigger('mouseleave')
    expect(wrapper.find('[role="dialog"]').exists()).toBe(false)

    await wrapper.trigger('mouseenter')
    await flushPromises()
    expect(wrapper.find('[role="dialog"]').exists()).toBe(true)
    expect(mocks.year).toHaveBeenCalledTimes(1)
  })

  it('opens the popover on focusin for keyboard accessibility', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('focusin')
    await flushPromises()

    expect(wrapper.find('[role="dialog"]').exists()).toBe(true)
  })

  it('caps the shortcuts at 5 even when there are more templates', async () => {
    const many = Array.from({ length: 8 }, (_, i) =>
      op({ id: i + 1, sign: '-', type_id: i + 1, user_id: 1, amount: i + 1, note: `t${i + 1}`, type: { id: i + 1, name: `T${i + 1}` }, date: '2026-01-01' }),
    )
    mocks.year.mockResolvedValue(many)
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(chips(wrapper)).toHaveLength(5)
  })

  it('shows an empty-state message when there are no operations', async () => {
    mocks.year.mockResolvedValue([])
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(wrapper.text()).toContain('Nessuna operazione')
    expect(chips(wrapper)).toHaveLength(0)
  })

  it('shows an error message when loading fails', async () => {
    mocks.year.mockRejectedValue(new Error('boom'))
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(wrapper.text()).toContain('Impossibile caricare')
  })
})
