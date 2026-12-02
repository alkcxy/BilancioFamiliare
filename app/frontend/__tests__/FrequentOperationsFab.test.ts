import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises, RouterLinkStub } from '@vue/test-utils'
import { nextTick } from 'vue'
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

// satellites are the router-links with an object `to`; the FAB itself has a string `to`
function satellites(wrapper: ReturnType<typeof mountFab>) {
  return wrapper
    .findAllComponents(RouterLinkStub)
    .filter((l) => typeof l.props('to') === 'object' && l.props('to') !== null)
}

function fabLink(wrapper: ReturnType<typeof mountFab>) {
  return wrapper.findAllComponents(RouterLinkStub).find((l) => l.props('to') === '/operations/new')!
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms))

describe('FrequentOperationsFab (fan of satellites)', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('(a) shows nothing by default and does not load data before the first hover', () => {
    const wrapper = mountFab()

    expect(wrapper.find('.fan-layer').exists()).toBe(false)
    expect(mocks.year).not.toHaveBeenCalled()

    const fab = fabLink(wrapper)
    expect(fab.exists()).toBe(true)
    expect(fab.text()).toBe('+')
  })

  it('(b) mouseenter on the wrapper opens the fan with satellite chips carrying the pre-filled query', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(mocks.year).toHaveBeenCalledTimes(1)
    expect(mocks.year).toHaveBeenCalledWith(expect.any(Number))
    expect(wrapper.find('.fan-layer').exists()).toBe(true)

    const links = satellites(wrapper)
    expect(links).toHaveLength(3)
    // Alimentari groups 3 occurrences (amounts 10/25/10) into one satellite: most recent wins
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
    // bigger circles with readable initials (still circles, not pills)
    expect(links[0].classes()).toContain('rounded-circle')
    expect(links[0].attributes('style')).toContain('3.75rem')
    expect(links[0].attributes('style')).toContain('1.15rem')
    expect(links[0].text()).toContain('AL') // initials of Alimentari
    expect(links[0].text()).toContain('3') // count badge
    expect(links[1].text()).toContain('ST') // initials of Stipendio
    expect(links[0].attributes('title')).toContain('Lidl')
    expect(links[0].attributes('title')).toContain('10,00')
  })

  it('(c) mouseleave on the FAB button (inside the wrapper) keeps the fan open', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()
    await fabLink(wrapper).trigger('mouseleave')
    await flushPromises()

    expect(wrapper.find('.fan-layer').exists()).toBe(true)
  })

  it('(d) mouseleave on the wrapper closes the fan after a short delay, without reloading on re-entry', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()
    await wrapper.trigger('mouseleave')
    // grace period: still open right after leaving the wrapper
    expect(wrapper.find('.fan-layer').exists()).toBe(true)

    await sleep(300)
    await nextTick()
    expect(wrapper.find('.fan-layer').exists()).toBe(false)

    await wrapper.trigger('mouseenter')
    await flushPromises()
    expect(wrapper.find('.fan-layer').exists()).toBe(true)
    expect(mocks.year).toHaveBeenCalledTimes(1) // (h) loaded once
  })

  it('(e) focusin opens the fan for keyboard accessibility', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('focusin')
    await flushPromises()

    expect(wrapper.find('.fan-layer').exists()).toBe(true)
    expect(satellites(wrapper).length).toBeGreaterThan(0)
  })

  it('(f) caps the satellites at 5 even when there are more templates', async () => {
    const many = Array.from({ length: 8 }, (_, i) =>
      op({ id: i + 1, sign: '-', type_id: i + 1, user_id: 1, amount: i + 1, note: `t${i + 1}`, type: { id: i + 1, name: `T${i + 1}` }, date: '2026-01-01' }),
    )
    mocks.year.mockResolvedValue(many)
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(satellites(wrapper)).toHaveLength(5)

    // satellites laid out on TWO distinct rows above the FAB
    const sats = satellites(wrapper)
    const rows: Record<string, number[]> = {}
    sats.forEach((s) => {
      const style = s.attributes('style')
      const t = /top: ([\d.]+)rem/.exec(style)![1]
      const l = Number(/left: ([\d.]+)rem/.exec(style)![1])
      ;(rows[t] ??= []).push(l)
    })
    expect(Object.keys(rows)).toHaveLength(2)
    expect(Object.values(rows).map((r) => r.length).sort((a, b) => b - a)).toEqual([3, 2])
    // same-row centers are farther apart than the old arc layout (> 4rem center distance)
    Object.values(rows).forEach((xs) => {
      xs.sort((a, b) => a - b)
      for (let i = 1; i < xs.length; i++) expect(xs[i] - xs[i - 1]).toBeGreaterThan(4)
    })
    // hover wrapper tall enough to contain both rows
    expect(wrapper.attributes('style')).toContain('18rem')
    // count badge sits OUTSIDE the circle (negative offset) so it never covers the label
    sats.forEach((s) => {
      const badge = s.find('.satellite-count')
      expect(badge.exists()).toBe(true)
      expect(badge.attributes('style')).toContain('top: -0.45rem')
      expect(badge.attributes('style')).toContain('right: -0.45rem')
    })
  })

  it('(g) shows an empty-state message when there are no operations', async () => {
    mocks.year.mockResolvedValue([])
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(wrapper.text()).toContain('Nessuna operazione')
    expect(satellites(wrapper)).toHaveLength(0)
  })

  it('(g) shows an error message when loading fails', async () => {
    mocks.year.mockRejectedValue(new Error('boom'))
    const wrapper = mountFab()

    await wrapper.trigger('mouseenter')
    await flushPromises()

    expect(wrapper.text()).toContain('Impossibile caricare')
  })
})
