import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import OperationShow from '../views/operations/OperationShow.vue'

const mocks = vi.hoisted(() => ({
  get: vi.fn(),
  destroy: vi.fn(),
  route: { params: { id: '7' } as Record<string, string> },
  push: vi.fn(),
}))

vi.mock('vue-router', () => ({
  useRoute: () => mocks.route,
  useRouter: () => ({ push: mocks.push }),
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: { template: '<a :href="to"><slot /></a>', props: ['to'] },
  },
}

vi.mock('../services/operationService', () => ({
  operationService: { get: mocks.get, destroy: mocks.destroy },
}))

const BASE_OP = {
  id: 7,
  note: 'Spesa',
  sign: '-',
  amount: 30,
  type_id: 1,
  user_id: 1,
  date: '2026-01-11',
  year: 2026,
  month: 1,
  day: 11,
  type: { id: 1, name: 'Alimentari' },
  user: { id: 1, name: 'Tester' },
  created_at: 0,
  updated_at: 0,
  url: '/operations/7.json',
}

describe('OperationShow', () => {
  beforeEach(() => {
    vi.clearAllMocks()
  })

  it('does not render any withdrawal section', async () => {
    mocks.get.mockResolvedValue({ ...BASE_OP })
    const wrapper = mount(OperationShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).not.toContain('Prelievi')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs.some((h) => h?.startsWith('/withdrawals/'))).toBe(false)
  })

  it('shows the recurrence group: link to the master, sibling operations and planned occurrences', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_OP,
      source_operation_id: 3,
      recurrence: {
        master_id: 3,
        master_date: '2026-01-01',
        siblings: [{ id: 8, date: '2026-02-15', amount: 800, sign: '-' }],
        planned: [{ date: '2026-04-15', amount: 800, sign: '-' }],
      },
    })
    const wrapper = mount(OperationShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza')
    expect(wrapper.text()).toContain('operazione n. 3 del 01/01/2026')
    expect(wrapper.text()).toContain('Altre operazioni create')
    expect(wrapper.text()).toContain('Prossime occorrenze previste')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/3')
    expect(hrefs).toContain('/operations/8')
  })

  it('shows the removed (suppressed) dates in the recurrence card', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_OP,
      recurrence: {
        master_id: 3,
        siblings: [],
        planned: [{ date: '2026-04-15', amount: 800, sign: '-' }],
        suppressed: ['2026-03-15'],
      },
    })
    const wrapper = mount(OperationShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Date rimosse:')
    expect(wrapper.text()).toContain('15/03/2026')
    expect(wrapper.find('.text-decoration-line-through').exists()).toBe(true)
  })

  it('shows the deactivated state on the master with an inactive rule', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_OP,
      repeat: 0,
      recurrence: { master_id: 7, master_date: '2026-01-11', siblings: [], planned: [], suppressed: [] },
    })
    const wrapper = mount(OperationShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza disattivata')
  })

  it('shows the active state on the master with an active rule', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_OP,
      repeat: 1,
      recurrence: {
        master_id: 7,
        master_date: '2026-01-11',
        siblings: [],
        planned: [{ date: '2026-04-15', amount: 30, sign: '-' }],
        suppressed: [],
      },
    })
    const wrapper = mount(OperationShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza attiva')
  })

  it('does not show the state line on a realized child', async () => {
    mocks.get.mockResolvedValue({
      ...BASE_OP,
      source_operation_id: 3,
      recurrence: { master_id: 3, master_date: '2026-01-01', siblings: [], planned: [], suppressed: [] },
    })
    const wrapper = mount(OperationShow, { global: GLOBAL_STUBS })
    await flushPromises()

    expect(wrapper.text()).not.toContain('Ricorrenza attiva')
    expect(wrapper.text()).not.toContain('Ricorrenza disattivata')
    expect(wrapper.text()).toContain('operazione n. 3')
  })
})
