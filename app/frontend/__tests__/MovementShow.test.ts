import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import MovementShow from '../views/MovementShow.vue'

const mocks = vi.hoisted(() => ({
  opGet: vi.fn(),
  opDestroy: vi.fn(),
  trGet: vi.fn(),
  trDestroy: vi.fn(),
  route: { params: { id: '7' } as Record<string, string> },
  push: vi.fn(),
}))

vi.mock('vue-router', () => ({
  useRoute: () => mocks.route,
  useRouter: () => ({ push: mocks.push }),
}))

const GLOBAL_STUBS = {
  stubs: {
    RouterLink: {
      props: ['to'],
      computed: {
        href(): string {
          const to = (this as unknown as { to: string | { path: string; query?: Record<string, unknown> } }).to
          if (typeof to === 'string') return to
          const q = new URLSearchParams(to.query as Record<string, string>).toString()
          return `${to.path}${q ? `?${q}` : ''}`
        },
      },
      template: '<a :href="href"><slot /></a>',
    },
  },
}

vi.mock('../services/operationService', () => ({
  operationService: { get: mocks.opGet, destroy: mocks.opDestroy },
}))

vi.mock('../services/transferService', () => ({
  transferService: { get: mocks.trGet, destroy: mocks.trDestroy },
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
  from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
  to_account: null,
  adjustment: false,
  created_at: 0,
  updated_at: 0,
  url: '/operations/7.json',
}

const BASE_TRANSFER = {
  id: 7,
  from_account_id: 1,
  to_account_id: 2,
  adjustment: false,
  amount: 350,
  date: '2026-12-26',
  year: 2026,
  month: 12,
  day: 26,
  note: 'versamento',
  from_account: { id: 1, name: 'Conto UniCredit', kind: 'bank' },
  to_account: { id: 2, name: 'Moneyfarm', kind: 'investment' },
  user: { id: 1, name: 'Tester' },
  type: { id: 3, name: 'Investimenti' },
  source_movement_id: null,
  created_at: '',
  updated_at: '',
}

function mountShow(kind: 'operation' | 'transfer') {
  return mount(MovementShow, { props: { kind }, global: GLOBAL_STUBS })
}

describe('MovementShow lato operazioni', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = { id: '7' }
  })

  it('shows the unified layout: sides, category, user, signed amount', async () => {
    mocks.opGet.mockResolvedValue({ ...BASE_OP })
    const wrapper = mountShow('operation')
    await flushPromises()

    expect(wrapper.text()).toContain('Operazione numero 7')
    expect(wrapper.text()).toContain('Conto in uscita: Conto UniCredit')
    expect(wrapper.text()).toContain('Conto in entrata: — (esterno)')
    expect(wrapper.text()).toContain('Tipo: Alimentari')
    expect(wrapper.text()).toContain('Utente: Tester')
    expect(wrapper.text()).toContain('- 30,00')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/7/edit')
    expect(hrefs.some((h) => h?.startsWith('/operations/new'))).toBe(true)
  })

  it('does not render any withdrawal section', async () => {
    mocks.opGet.mockResolvedValue({ ...BASE_OP })
    const wrapper = mountShow('operation')
    await flushPromises()

    expect(wrapper.text()).not.toContain('Prelievi')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs.some((h) => h?.startsWith('/withdrawals/'))).toBe(false)
  })

  it('shows the recurrence group: master link inside the card, siblings and planned occurrences', async () => {
    mocks.opGet.mockResolvedValue({
      ...BASE_OP,
      source_operation_id: 3,
      recurrence: {
        master_id: 3,
        master_date: '2026-01-01',
        siblings: [{ id: 8, date: '2026-02-15', amount: 800, sign: '-' }],
        planned: [{ date: '2026-04-15', amount: 800, sign: '-' }],
        suppressed: [],
      },
    })
    const wrapper = mountShow('operation')
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza')
    expect(wrapper.text()).toContain('Occorrenze create:')
    expect(wrapper.text()).toContain('Prossime occorrenze previste')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/operations/3')
    expect(hrefs).toContain('/operations/8')
    const masterLink = wrapper.findAll('a').find((a) => a.attributes('href') === '/operations/3')
    expect(masterLink?.classes()).toContain('badge')
    expect(masterLink?.classes()).toContain('text-bg-success')
    expect(masterLink?.text()).toBe('01/01/2026')
    expect(wrapper.text()).toContain('Creato da:')
    expect(wrapper.text()).not.toContain('Creato dalla ricorrenza')
    const strongs = wrapper.findAll('strong').map((s) => s.text())
    expect(strongs).toContain('Creato da:')
    const html = wrapper.html()
    expect(html).toContain('Creato da:</strong> <a')
    expect(html).toContain('Occorrenze create:</strong> <a')
    expect(html).not.toMatch(/<\/strong>\s{2}/)
    expect(html).toContain('Prossime occorrenze previste:</strong> <span')
  })

  it('shows the removed (suppressed) dates in the recurrence card', async () => {
    mocks.opGet.mockResolvedValue({
      ...BASE_OP,
      recurrence: {
        master_id: 7,
        master_date: '2026-01-11',
        siblings: [],
        planned: [{ date: '2026-04-15', amount: 800, sign: '-' }],
        suppressed: ['2026-03-15'],
      },
    })
    const wrapper = mountShow('operation')
    await flushPromises()

    expect(wrapper.text()).toContain('Date rimosse:')
    expect(wrapper.text()).toContain('15/03/2026')
    expect(wrapper.find('.text-decoration-line-through').exists()).toBe(true)
  })

  it('does not render the recurrence card without the recurrence group', async () => {
    mocks.opGet.mockResolvedValue({ ...BASE_OP })
    const wrapper = mountShow('operation')
    await flushPromises()

    expect(wrapper.text()).not.toContain('Ricorrenza')
  })

  it('destroys the operation and returns to its month', async () => {
    mocks.opGet.mockResolvedValue({ ...BASE_OP })
    mocks.opDestroy.mockResolvedValue(undefined)
    vi.stubGlobal('confirm', vi.fn(() => true))
    const wrapper = mountShow('operation')
    await flushPromises()

    await wrapper.find('button.btn-danger').trigger('click')
    await flushPromises()
    expect(mocks.opDestroy).toHaveBeenCalledWith(7)
    expect(mocks.push).toHaveBeenCalledWith('/operations/2026/01')
    vi.unstubAllGlobals()
  })
})

describe('MovementShow lato trasferimenti', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    mocks.route.params = { id: '7' }
  })

  it('shows the same unified layout with both account sides', async () => {
    mocks.trGet.mockResolvedValue({ ...BASE_TRANSFER })
    const wrapper = mountShow('transfer')
    await flushPromises()

    expect(wrapper.text()).toContain('Trasferimento numero 7')
    expect(wrapper.text()).toContain('Conto in uscita: Conto UniCredit')
    expect(wrapper.text()).toContain('Conto in entrata: Moneyfarm')
    expect(wrapper.text()).toContain('350,00')
    expect(wrapper.text()).toContain('Tipo: Investimenti')
    expect(wrapper.text()).toContain('Utente: Tester')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/7/edit')
    expect(hrefs.some((h) => h?.startsWith('/transfers/new'))).toBe(true)
  })

  it('titles one-side rows as adjustment and hides the similar button', async () => {
    mocks.trGet.mockResolvedValue({
      ...BASE_TRANSFER,
      adjustment: true,
      from_account_id: null,
      from_account: null,
      type: null,
    })
    const wrapper = mountShow('transfer')
    await flushPromises()

    expect(wrapper.text()).toContain('Aggiustamento numero 7')
    expect(wrapper.text()).toContain('— (esterno)')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs.some((h) => h?.startsWith('/transfers/new'))).toBe(false)
  })

  it('shows the recurrence card from the shared group: siblings, planned and suppressed', async () => {
    mocks.trGet.mockResolvedValue({
      ...BASE_TRANSFER,
      recurrence: {
        master_id: 7,
        master_date: '2026-12-26',
        siblings: [{ id: 8, date: '2027-01-26', amount: 350, sign: null }],
        planned: [{ date: '2027-02-26', amount: 350, sign: null }],
        suppressed: ['2027-03-26'],
      },
    })
    const wrapper = mountShow('transfer')
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza')
    expect(wrapper.text()).toContain('Occorrenze create:')
    expect(wrapper.text()).toContain('Prossime occorrenze previste')
    expect(wrapper.text()).toContain('Date rimosse:')
    expect(wrapper.text()).toContain('26/03/2027')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/8')
  })

  it('hides the recurrence card when the group is absent (deactivated rule)', async () => {
    mocks.trGet.mockResolvedValue({ ...BASE_TRANSFER, repeat: 0 })
    const wrapper = mountShow('transfer')
    await flushPromises()

    expect(wrapper.text()).not.toContain('Ricorrenza')
  })

  it('links a realized occurrence to its master inside the card', async () => {
    mocks.trGet.mockResolvedValue({
      ...BASE_TRANSFER,
      source_movement_id: 3,
      recurrence: { master_id: 3, master_date: '2026-01-01', siblings: [], planned: [], suppressed: [] },
    })
    const wrapper = mountShow('transfer')
    await flushPromises()

    expect(wrapper.text()).toContain('Ricorrenza')
    const hrefs = wrapper.findAll('a').map((a) => a.attributes('href'))
    expect(hrefs).toContain('/transfers/3')
    const masterLink = wrapper.findAll('a').find((a) => a.attributes('href') === '/transfers/3')
    expect(masterLink?.classes()).toContain('badge')
    expect(masterLink?.classes()).toContain('text-bg-success')
    expect(masterLink?.text()).toBe('01/01/2026')
    expect(wrapper.text()).toContain('Creato da:')
    expect(wrapper.text()).not.toContain('Creato dalla ricorrenza')
    const strongs = wrapper.findAll('strong').map((s) => s.text())
    expect(strongs).toContain('Creato da:')
  })

  it('destroys the transfer and returns to the list', async () => {
    mocks.trGet.mockResolvedValue({ ...BASE_TRANSFER })
    mocks.trDestroy.mockResolvedValue(undefined)
    vi.stubGlobal('confirm', vi.fn(() => true))
    const wrapper = mountShow('transfer')
    await flushPromises()

    await wrapper.find('button.btn-danger').trigger('click')
    await flushPromises()
    expect(mocks.trDestroy).toHaveBeenCalledWith(7)
    expect(mocks.push).toHaveBeenCalledWith('/transfers')
    vi.unstubAllGlobals()
  })
})
