import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises, RouterLinkStub } from '@vue/test-utils'
import { nextTick, Transition } from 'vue'
import FrequentOperationsFab from '../components/FrequentOperationsFab.vue'
import fabSource from '../components/FrequentOperationsFab.vue?raw'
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

async function openViaFab(wrapper: ReturnType<typeof mountFab>) {
  await fabLink(wrapper).trigger('mouseenter')
  await flushPromises()
}

describe('FrequentOperationsFab (FAB-only hover, pointer-events passthrough)', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('(a) hovering the big wrapper does NOT open the menu and does not load data; nothing is shown by default', async () => {
    const wrapper = mountFab()

    expect(wrapper.find('.fan-layer').exists()).toBe(false)
    expect(mocks.year).not.toHaveBeenCalled()

    await wrapper.trigger('mouseenter') // wrapper hover must not open
    await flushPromises()
    expect(wrapper.find('.fan-layer').exists()).toBe(false)
    expect(mocks.year).not.toHaveBeenCalled()

    const fab = fabLink(wrapper)
    expect(fab.exists()).toBe(true)
    expect(fab.text()).toBe('+')
  })

  it('(b) mouseenter on the FAB opens the column with pill satellites carrying the full name, sign, amount and the pre-filled query', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await openViaFab(wrapper)

    expect(mocks.year).toHaveBeenCalledTimes(1)
    expect(mocks.year).toHaveBeenCalledWith(expect.any(Number))
    expect(wrapper.find('.fan-layer').exists()).toBe(true)

    const links = satellites(wrapper)
    expect(links).toHaveLength(3)
    // alimentary groups 3 occurrences (amounts 10/25/10) into one satellite: most recent wins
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

    // pills with the FULL type name + sign + formatted amount (no initials)
    expect(links[0].classes()).toContain('rounded-pill')
    expect(links[0].text()).toContain('Alimentari')
    expect(links[0].text()).toContain('−')
    expect(links[0].text()).toContain('10,00')
    expect(links[0].text()).toContain('3') // count badge
    expect(links[1].text()).toContain('Stipendio')
    expect(links[1].text()).toContain('+1000,00')
    expect(links[0].attributes('title')).toContain('Lidl')
  })

  it('(c) mouseleave on the FAB towards a pill (relatedTarget inside the fan) keeps the menu open', async () => {
    vi.useFakeTimers()
    try {
      mocks.year.mockResolvedValue(opsFixture())
      const wrapper = mountFab()
      await fabLink(wrapper).trigger('mouseenter')
      await vi.advanceTimersByTimeAsync(0)
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(true)

      const pill = satellites(wrapper)[0]
      await fabLink(wrapper).trigger('mouseleave', { relatedTarget: pill.element })
      await vi.advanceTimersByTimeAsync(500)
      await nextTick()

      expect(wrapper.find('.fan-layer').exists()).toBe(true)
      expect(mocks.year).toHaveBeenCalledTimes(1)
    } finally {
      vi.useRealTimers()
    }
  })

  it('(d) mouseleave on the FAB towards an external element closes after the 180ms delay', async () => {
    vi.useFakeTimers()
    try {
      mocks.year.mockResolvedValue(opsFixture())
      const wrapper = mountFab()
      await fabLink(wrapper).trigger('mouseenter')
      await vi.advanceTimersByTimeAsync(0)
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(true)

      await fabLink(wrapper).trigger('mouseleave', { relatedTarget: document.body })
      await vi.advanceTimersByTimeAsync(179)
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(true) // grace period

      await vi.advanceTimersByTimeAsync(1)
      await vi.advanceTimersByTimeAsync(50)
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(false)
    } finally {
      vi.useRealTimers()
    }
  })

  it('(e) re-entering the fan layer while the close timer is active cancels it and keeps the menu open', async () => {
    vi.useFakeTimers()
    try {
      mocks.year.mockResolvedValue(opsFixture())
      const wrapper = mountFab()
      await fabLink(wrapper).trigger('mouseenter')
      await vi.advanceTimersByTimeAsync(0)
      await nextTick()

      await fabLink(wrapper).trigger('mouseleave', { relatedTarget: document.body }) // close timer starts
      await wrapper.find('.fan-layer').trigger('mouseenter') // pointer moves onto a pill: cancel
      await vi.advanceTimersByTimeAsync(500)
      await nextTick()

      expect(wrapper.find('.fan-layer').exists()).toBe(true)
      expect(mocks.year).toHaveBeenCalledTimes(1) // still loaded only once
    } finally {
      vi.useRealTimers()
    }
  })

  it('(f) the big wrapper is pointer-events:none (page below stays interactive); FAB and fan layer are auto', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    expect(wrapper.attributes('style')).toContain('pointer-events: none')
    expect(fabLink(wrapper).attributes('style')).toContain('pointer-events: auto')

    await openViaFab(wrapper)
    expect(wrapper.find('.fan-layer').attributes('style')).toContain('pointer-events: auto')
  })

  it('(g) focusin opens the column for keyboard accessibility', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    await wrapper.trigger('focusin')
    await flushPromises()

    expect(wrapper.find('.fan-layer').exists()).toBe(true)
    expect(satellites(wrapper).length).toBeGreaterThan(0)
  })

  it('(h) caps the satellites at 5 in a vertical wavy column above the FAB, badge outside', async () => {
    const many = Array.from({ length: 8 }, (_, i) =>
      op({ id: i + 1, sign: '-', type_id: i + 1, user_id: 1, amount: i + 1, note: `t${i + 1}`, type: { id: i + 1, name: `T${i + 1}` }, date: '2026-01-01' }),
    )
    mocks.year.mockResolvedValue(many)
    const wrapper = mountFab()

    await openViaFab(wrapper)

    const sats = satellites(wrapper)
    expect(sats).toHaveLength(5)

    // vertical wavy column: distinct decreasing tops (one above the other), oscillating lefts, all inside the wrapper
    const WRAPPER_W = 20
    const WRAPPER_H = 22
    const cx = WRAPPER_W - 1.5 - 3.5 / 2
    const positions = sats.map((s) => {
      const style = s.attributes('style')
      const l = Number(/left: ([\d.-]+)rem/.exec(style)![1])
      const t = Number(/top: ([\d.-]+)rem/.exec(style)![1])
      expect(l).toBeGreaterThanOrEqual(0)
      expect(l).toBeLessThanOrEqual(WRAPPER_W)
      expect(t).toBeGreaterThanOrEqual(0)
      expect(t).toBeLessThanOrEqual(WRAPPER_H)
      return { l, t }
    })
    const tops = positions.map((p) => p.t)
    expect(new Set(tops).size).toBe(5)
    for (let i = 1; i < tops.length; i++) expect(tops[i]).toBeLessThan(tops[i - 1])
    const lefts = positions.map((p) => p.l)
    expect(new Set(lefts).size).toBeGreaterThanOrEqual(2) // wavy horizontal offset
    lefts.forEach((l) => expect(Math.abs(l - cx)).toBeCloseTo(1.5, 5))
    // wrapper tall enough for the whole column
    expect(wrapper.attributes('style')).toContain('22rem')
    // count badge sits OUTSIDE the pill (negative offset) so it never covers the label
    sats.forEach((s) => {
      const badge = s.find('.satellite-count')
      expect(badge.exists()).toBe(true)
      expect(badge.attributes('style')).toContain('top: -0.45rem')
      expect(badge.attributes('style')).toContain('right: -0.45rem')
    })
  })

  it('(i) wraps the satellite column in a Transition with mirrored enter/leave CSS classes', async () => {
    mocks.year.mockResolvedValue(opsFixture())
    const wrapper = mountFab()

    expect(wrapper.findComponent(Transition).exists()).toBe(true)
    expect(fabSource).toContain('<Transition name="fan">')
    expect(fabSource).toContain('fan-enter-active')
    expect(fabSource).toContain('fan-enter-from')
    expect(fabSource).toContain('fan-leave-active')
    expect(fabSource).toContain('fan-leave-to')

    await openViaFab(wrapper)
    expect(wrapper.find('.fan-layer').exists()).toBe(true)
  })

  it('(j) after mouseleave to an external element the 180ms hide delay elapses, then the leave transition removes the pills', async () => {
    vi.useFakeTimers()
    try {
      mocks.year.mockResolvedValue(opsFixture())
      const wrapper = mountFab()
      await fabLink(wrapper).trigger('mouseenter')
      await vi.advanceTimersByTimeAsync(0)
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(true)

      await fabLink(wrapper).trigger('mouseleave', { relatedTarget: document.body })
      await vi.advanceTimersByTimeAsync(179)
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(true) // grace period

      await vi.advanceTimersByTimeAsync(1) // 180ms: hide timer fires, open = false, leave starts
      await vi.advanceTimersByTimeAsync(50) // leave transition (0-duration in jsdom) completes
      await nextTick()
      expect(wrapper.find('.fan-layer').exists()).toBe(false)
    } finally {
      vi.useRealTimers()
    }
  })

  it('(k) shows an empty-state message when there are no operations', async () => {
    mocks.year.mockResolvedValue([])
    const wrapper = mountFab()

    await openViaFab(wrapper)

    expect(wrapper.text()).toContain('Nessuna operazione')
    expect(satellites(wrapper)).toHaveLength(0)
  })

  it('(k) shows an error message when loading fails', async () => {
    mocks.year.mockRejectedValue(new Error('boom'))
    const wrapper = mountFab()

    await openViaFab(wrapper)

    expect(wrapper.text()).toContain('Impossibile caricare')
  })
})
