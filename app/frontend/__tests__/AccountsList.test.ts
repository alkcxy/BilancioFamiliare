import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import AccountsList from '../views/accounts/AccountsList.vue'

const ACCOUNTS = [
  { id: 1, name: 'Conto UniCredit', iban: 'IT60X0542811101000000123456', kind: 'bank', allow_negative: false, opening_balance: 1000, opening_date: '2027-01-01', user_id: 1, user: { id: 1, name: 'User One' }, balance: 800, description: 'Conto principale', created_at: '', updated_at: '', url: '' },
  { id: 2, name: 'Contanti', iban: null, kind: 'cash', allow_negative: false, opening_balance: 0, opening_date: '2027-01-01', user_id: null, user: null, balance: 200, description: null, created_at: '', updated_at: '', url: '' },
  { id: 3, name: 'Conto Misterioso', iban: null, kind: 'bank', allow_negative: true, opening_balance: -50, opening_date: '2027-01-01', user_id: null, user: null, balance: -50, description: null, created_at: '', updated_at: '', url: '' },
  { id: 4, name: 'Broker ETF', iban: null, kind: 'investment', allow_negative: false, opening_balance: 5000, opening_date: '2027-01-01', user_id: 1, user: { id: 1, name: 'User One' }, balance: 5200, last_activity_at: '2027-05-10', description: null, created_at: '', updated_at: '', url: '' },
  { id: 5, name: 'Broker vecchio', iban: null, kind: 'investment', allow_negative: false, opening_balance: 1000, opening_date: '2027-01-01', user_id: 1, user: { id: 1, name: 'User One' }, balance: 900, last_activity_at: '2026-01-15', description: null, created_at: '', updated_at: '', url: '' },
]

const SUMMARY = {
  accounts: [
    { id: 1, name: 'Conto UniCredit', kind: 'bank', balance: 800 },
    { id: 2, name: 'Contanti', kind: 'cash', balance: 200 },
    { id: 4, name: 'Altro conto fuori pagina', kind: 'bank', balance: 500 },
  ],
  total_balance: 1500,
  cash_balance: 200,
  totals_by_kind: { bank: 1300, cash: 200, investment: 0 },
}

const mocks = vi.hoisted(() => ({ getPage: vi.fn(), destroy: vi.fn(), summary: vi.fn() }))

vi.mock('../services/accountService', () => ({
  accountService: {
    getPage: mocks.getPage,
    destroy: mocks.destroy,
    summary: mocks.summary,
  },
}))

vi.mock('../components/charts/DoughnutChart.vue', () => ({
  default: { name: 'DoughnutChart', props: ['data'], template: '<div class="doughnut-stub" />' },
}))

describe('AccountsList', () => {
  beforeEach(() => {
    mocks.getPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: ACCOUNTS, page, per_page: 30, total: ACCOUNTS.length }),
    )
    mocks.summary.mockResolvedValue(SUMMARY)
  })

  it('paginates with the bar above and below the table', async () => {
    mocks.getPage.mockImplementation((page = 1) =>
      Promise.resolve({ items: [{ ...ACCOUNTS[0], id: page }], page, per_page: 30, total: 55 }),
    )
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    expect(wrapper.findAll('.pagination-bar').length).toBe(2)
    expect(mocks.getPage).toHaveBeenCalledWith(1)
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(mocks.getPage).toHaveBeenLastCalledWith(2)
  })

  it('lists all accounts with their IBAN', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    expect(rows).toHaveLength(5)
    expect(wrapper.text()).toContain('Conto UniCredit')
    expect(wrapper.text()).toContain('IT60X0542811101000000123456')
    expect(wrapper.text()).toContain('Contanti')
    expect(wrapper.text()).toContain('IBAN')
  })

  it('shows type, owner, opening balance and current balance columns', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const text = wrapper.text()
    expect(text).toContain('Tipo')
    expect(text).toContain('Appartiene a')
    expect(text).toContain('Saldo iniziale')
    expect(text).toContain('💵 Contanti')
    expect(text).toContain('🏦 Banca')
    expect(text).toContain('User One')
    expect(text).toContain('Nessuno')
    expect(text).toContain('1000,00')
    expect(text).toContain('800,00')
    expect(text).toContain('consente negativo')
  })

  it('shows last activity on investment accounts and flags values older than 30 days', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot /></a>' } } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    const fresh = rows.find((r) => r.text().includes('Broker ETF'))!
    const stale = rows.find((r) => r.text().includes('Broker vecchio'))!
    const bank = rows.find((r) => r.text().includes('Conto UniCredit'))!

    // fresh investment account: last activity shown, no warning
    expect(fresh.text()).toContain('Ultimo aggiornamento:')
    expect(fresh.text()).not.toContain('da aggiornare')
    // stale investment account (> 30 days): warning badge
    expect(stale.text()).toContain('da aggiornare')
    // non-investment accounts: no activity line at all
    expect(bank.text()).not.toContain('Ultimo aggiornamento')
  })

  it('shows the balance pie chart above the table using all accounts from the summary', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const chart = wrapper.findComponent({ name: 'DoughnutChart' })
    expect(chart.exists()).toBe(true)
    expect(chart.props('data').labels).toEqual(['Conto UniCredit', 'Contanti', 'Altro conto fuori pagina'])
    // the chart card is rendered before the table
    const html = wrapper.html()
    expect(html.indexOf('Distribuzione dei saldi')).toBeLessThan(html.indexOf('<table'))
  })

  it('shows the bank logo image for recognized bank names', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const uniRow = wrapper.findAll('tbody tr').find((r) => r.text().includes('Conto UniCredit'))!
    const img = uniRow.find('img.account-logo')
    expect(img.exists()).toBe(true)
    expect(img.attributes('src')).toBe('/logos/unicredit.svg')
    expect(uniRow.find('i.bi').exists()).toBe(false)
    // logo in its own fixed-size column, checkbox column first, name and badge two cells later
    expect(uniRow.find('td.col-icon .account-badge img.account-logo').exists()).toBe(true)
    const cells = uniRow.findAll('td')
    expect(cells[2].text()).toContain('Conto UniCredit')
  })

  it('falls back to the cash icon for cash accounts and the bank icon otherwise when the name is not recognized', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    const cashRow = rows.find((r) => r.text().includes('Contanti'))!
    const unknownRow = rows.find((r) => r.text().includes('Conto Misterioso'))!
    expect(cashRow.find('i.bi-cash').exists()).toBe(true)
    expect(unknownRow.find('i.bi-bank').exists()).toBe(true)
    expect(unknownRow.find('img.account-logo').exists()).toBe(false)
  })

  it('falls back to the icon when the logo file fails to load', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const uniRow = wrapper.findAll('tbody tr').find((r) => r.text().includes('Conto UniCredit'))!
    const img = uniRow.find('img.account-logo')
    expect(img.exists()).toBe(true)
    await img.trigger('error')
    expect(uniRow.find('img.account-logo').exists()).toBe(false)
    expect(uniRow.find('i.bi-bank').exists()).toBe(true)
  })

  it('shows the optional description under the account name', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    expect(wrapper.text()).toContain('Conto principale')
  })

  it('shows a Contanti badge on cash accounts and a Banca badge on the others', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const rows = wrapper.findAll('tbody tr')
    const cashRow = rows.find((r) => r.text().includes('Contanti'))!
    const bankRow = rows.find((r) => r.text().includes('Conto UniCredit'))!
    const unknownRow = rows.find((r) => r.text().includes('Conto Misterioso'))!
    expect(cashRow.find('.badge').text()).toContain('Contanti')
    expect(bankRow.find('.badge').text()).toContain('Banca')
    expect(unknownRow.find('.badge').text()).toContain('Banca')
  })

  it('shows the totals card with the full summary when no account is selected', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const totals = wrapper.get('[data-testid="accounts-totals"]')
    expect(totals.text()).toContain('Totale')
    expect(totals.text()).toContain('1500,00')
    expect(totals.text()).toContain('🏦 Banca')
    expect(totals.text()).toContain('💵 Contanti')
    expect(totals.text()).toContain('📈 Investimento')
  })

  it('reloads the totals with account_ids when an account is selected', async () => {
    const FILTERED = {
      accounts: [{ id: 1, name: 'Conto UniCredit', kind: 'bank', balance: 800 }],
      total_balance: 800,
      cash_balance: 0,
      totals_by_kind: { bank: 800, cash: 0, investment: 0 },
    }
    mocks.summary.mockImplementation((opts?: { account_ids?: number[] }) =>
      Promise.resolve(opts?.account_ids?.length ? FILTERED : SUMMARY),
    )
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    await wrapper.get('[data-testid="select-account-1"]').setValue(true)
    await flushPromises()
    expect(mocks.summary).toHaveBeenCalledWith({ account_ids: [1] })
    const totals = wrapper.get('[data-testid="accounts-totals"]')
    expect(totals.text()).toContain('800,00')
    expect(totals.find('.badge').text()).toBe('1')
  })

  it('returns to the full totals when all accounts are deselected', async () => {
    const wrapper = mount(AccountsList, { global: { stubs: { RouterLink: { template: '<a><slot />' } } } })
    await flushPromises()
    const checkbox = wrapper.get('[data-testid="select-account-1"]')
    await checkbox.setValue(true)
    await flushPromises()
    await checkbox.setValue(false)
    await flushPromises()
    const totals = wrapper.get('[data-testid="accounts-totals"]')
    expect(totals.text()).toContain('1500,00')
  })
})
