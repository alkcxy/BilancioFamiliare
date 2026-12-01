import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import FrequentOperations from '../components/FrequentOperations.vue'
import { op } from './fixtures/operation'
import type { Operation } from '../types'

const mocks = vi.hoisted(() => ({
  year: vi.fn(),
}))

vi.mock('../services/operationService', () => ({
  operationService: { year: mocks.year },
}))

const RouterLinkStub = { name: 'RouterLink', props: ['to'], template: '<a><slot /></a>' }

function opsFixture(): Operation[] {
  const lidl = { id: 1, name: 'Alimentari' }
  const stipendio = { id: 2, name: 'Stipendio' }
  return [
    // Alimentari/Lidl x3 (most frequent)
    op({ id: 1, sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', type: lidl, date: '2026-01-05' }),
    op({ id: 2, sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', type: lidl, date: '2026-02-05' }),
    op({ id: 3, sign: '-', type_id: 1, user_id: 1, amount: 10, note: 'Lidl', type: lidl, date: '2026-03-05' }),
    // Stipendio x2
    op({ id: 4, sign: '+', type_id: 2, user_id: 1, amount: 1000, note: '', type: stipendio, date: '2026-01-31' }),
    op({ id: 5, sign: '+', type_id: 2, user_id: 1, amount: 1000, note: '', type: stipendio, date: '2026-02-28' }),
    // one-off
    op({ id: 6, sign: '-', type_id: 3, user_id: 2, amount: 50, note: 'Extra', type: { id: 3, name: 'Extra' }, user: { id: 2, name: 'Altro' }, date: '2026-03-10' }),
  ]
}

async function mountCard() {
  const wrapper = mount(FrequentOperations, {
    global: { stubs: { RouterLink: RouterLinkStub } },
  })
  await flushPromises()
  return wrapper
}

describe('FrequentOperations', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('loads the current year and renders one shortcut per frequent template, most frequent first', async () => {
    mocks.year.mockResolvedValue(opsFixture())

    const wrapper = await mountCard()

    expect(mocks.year).toHaveBeenCalledWith(expect.any(Number))
    const links = wrapper.findAllComponents(RouterLinkStub)
    expect(links).toHaveLength(3)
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
    expect(wrapper.text()).toContain('2×')
    expect(wrapper.text()).toContain('Alimentari')
  })

  it('caps the shortcuts at 5 even when there are more templates', async () => {
    const many = Array.from({ length: 8 }, (_, i) =>
      op({ id: i + 1, sign: '-', type_id: i + 1, user_id: 1, amount: i + 1, note: `t${i + 1}`, type: { id: i + 1, name: `T${i + 1}` }, date: '2026-01-01' }),
    )
    mocks.year.mockResolvedValue(many)

    const wrapper = await mountCard()

    expect(wrapper.findAllComponents(RouterLinkStub)).toHaveLength(5)
  })

  it('shows an empty-state message when there are no operations', async () => {
    mocks.year.mockResolvedValue([])

    const wrapper = await mountCard()

    expect(wrapper.text()).toContain('Nessuna operazione')
    expect(wrapper.findAllComponents(RouterLinkStub)).toHaveLength(0)
  })

  it('shows an error message when loading fails', async () => {
    mocks.year.mockRejectedValue(new Error('boom'))

    const wrapper = await mountCard()

    expect(wrapper.text()).toContain('Impossibile caricare')
  })
})
