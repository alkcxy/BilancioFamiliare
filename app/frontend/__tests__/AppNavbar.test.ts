import { describe, it, expect, vi, beforeEach } from 'vitest'
import { mount, RouterLinkStub } from '@vue/test-utils'
import { reactive } from 'vue'
import App from '../App.vue'

const mockRoute = reactive({
  params: {} as Record<string, string>,
  fullPath: '/',
  name: undefined as string | undefined,
})

vi.mock('vue-router', () => ({
  useRoute: () => mockRoute,
}))

vi.mock('../stores/auth', () => ({
  useAuthStore: () => ({ isAuthenticated: true, currentUser: { id: 7, name: 'Test', email: 'test@example.com' } }),
}))

vi.mock('../stores/operations', () => ({
  useOperationsStore: () => ({ maxByYear: [{ year: 2025 }, { year: 2026 }] }),
}))

vi.mock('../services/operationService', () => ({
  operationService: { getMax: vi.fn().mockResolvedValue(undefined) },
}))

vi.mock('../lib/cable', () => ({
  connectCable: vi.fn(),
  disconnectCable: vi.fn(),
}))

function mountApp(params: Record<string, string> = {}) {
  mockRoute.params = params
  return mount(App, {
    global: {
      stubs: { RouterLink: RouterLinkStub, RouterView: true },
    },
  })
}

function dropdownToggles(wrapper: ReturnType<typeof mountApp>) {
  return wrapper.findAll('a.dropdown-toggle').map((a) => a.text())
}

describe('App navbar year/month selection', () => {
  beforeEach(() => {
    mockRoute.params = {}
    mockRoute.fullPath = '/'
    mockRoute.name = undefined
  })

  it('shows generic labels and links months to the current year by default', () => {
    const wrapper = mountApp()
    const toggles = dropdownToggles(wrapper)
    expect(toggles).toContain('Anno')
    expect(toggles).toContain('Mese')

    const currentYear = new Date().getFullYear()
    const monthLinks = wrapper
      .findAllComponents(RouterLinkStub)
      .map((l) => l.props('to'))
      .filter((to) => /^\/operations\/\d{4}\/\d{2}$/.test(String(to)))
    expect(monthLinks).toHaveLength(12)
    expect(monthLinks[1]).toBe(`/operations/${currentYear}/02`)
  })

  it('shows year and month names on a month route', () => {
    const wrapper = mountApp({ year: '2026', month: '02' })
    const toggles = dropdownToggles(wrapper)
    expect(toggles).toContain('2026')
    expect(toggles).toContain('Febbraio')
  })

  it('shows the year and a generic month on a year route, linking months to that year', () => {
    const wrapper = mountApp({ year: '2025' })
    const toggles = dropdownToggles(wrapper)
    expect(toggles).toContain('2025')
    expect(toggles).toContain('Mese')

    const monthLinks = wrapper
      .findAllComponents(RouterLinkStub)
      .map((l) => l.props('to'))
      .filter((to) => /^\/operations\/\d{4}\/\d{2}$/.test(String(to)))
    expect(monthLinks[8]).toBe('/operations/2025/09')
  })

  it('lists every month of the year in the dropdown', () => {
    const wrapper = mountApp()
    const names = wrapper
      .findAllComponents(RouterLinkStub)
      .filter((l) => /^\/operations\/\d{4}\/\d{2}$/.test(String(l.props('to'))))
      .map((l) => l.text())
    expect(names).toEqual([
      'Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno',
      'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre',
    ])
  })

  it('resets both labels on unrelated routes', () => {
    const wrapper = mountApp({ id: '42' })
    const toggles = dropdownToggles(wrapper)
    expect(toggles).toContain('Anno')
    expect(toggles).toContain('Mese')
  })

  it('has a top-level Previsione nav link to /forecast', () => {
    const wrapper = mountApp()
    const links = wrapper.findAllComponents(RouterLinkStub)
    const prev = links.find((l) => l.props('to') === '/forecast')
    expect(prev).toBeTruthy()
    expect(prev!.text()).toBe('Previsione')
    // top-level item: not inside any dropdown menu
    expect(prev!.element.closest('.dropdown-menu')).toBeNull()
  })

  it('has a top-level Ricorrenze nav link to /recurrences', () => {
    const wrapper = mountApp()
    const links = wrapper.findAllComponents(RouterLinkStub)
    const rec = links.find((l) => l.props('to') === '/recurrences')
    expect(rec).toBeTruthy()
    expect(rec!.text()).toBe('Ricorrenze')
    expect(rec!.element.closest('.dropdown-menu')).toBeNull()
  })
})

describe('App navbar sticky behaviour', () => {
  it('keeps the navbar sticky at the top of the viewport', () => {
    const wrapper = mountApp()
    const nav = wrapper.find('nav.navbar')
    expect(nav.exists()).toBe(true)
    expect(nav.classes()).toContain('sticky-top')
  })

  it('spans the full viewport width with content aligned in a container', () => {
    const wrapper = mountApp()
    const nav = wrapper.find('nav.navbar')
    expect(nav.exists()).toBe(true)
    expect(nav.element.parentElement?.classList.contains('container')).toBe(false)
    expect(nav.find(':scope > .container').exists()).toBe(true)
  })
})

describe('App navbar profile menu', () => {
  it('has the user-name dropdown on the right with Le mie info (own user edit) and Token API', () => {
    const wrapper = mountApp()
    const toggles = dropdownToggles(wrapper)
    expect(toggles).toContain('Test') // user name as dropdown toggle
    expect(toggles).not.toContain('Profilo')
    expect(toggles).not.toContain('API')

    const links = wrapper.findAllComponents(RouterLinkStub).map((c) => c.props('to'))
    expect(links).toContain('/users/7/edit')
    expect(links).toContain('/api-tokens')
    expect(links).toContain('/logout')
  })
})
