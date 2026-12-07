import { describe, it, expect, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import UsersList from '../views/users/UsersList.vue'

const USERS = [
  { id: 1, name: 'User One', email: 'one@example.com', blocked: false, created_at: '', updated_at: '', url: '' },
  { id: 2, name: 'User Two', email: 'two@example.com', blocked: false, created_at: '', updated_at: '', url: '' },
]

vi.mock('../services/userService', () => ({
  userService: {
    getPage: vi.fn((page = 1) => Promise.resolve({ items: USERS, page, per_page: 30, total: 55 })),
  },
}))

describe('UsersList', () => {
  it('lists users and paginates with the bar above and below the table', async () => {
    const { userService } = await import('../services/userService')
    const wrapper = mount(UsersList, { global: { stubs: { RouterLink: true } } })
    await flushPromises()
    expect(wrapper.text()).toContain('User One')
    expect(wrapper.text()).toContain('User Two')
    expect(wrapper.findAll('.pagination-bar').length).toBe(2)
    expect(vi.mocked(userService.getPage)).toHaveBeenCalledWith(1)

    vi.mocked(userService.getPage).mockImplementation((page = 1) =>
      Promise.resolve({ items: [{ ...USERS[0], id: page }], page, per_page: 30, total: 55 }),
    )
    await wrapper.findAll('[data-testid="page-next"]')[0].trigger('click')
    await flushPromises()
    expect(vi.mocked(userService.getPage)).toHaveBeenLastCalledWith(2)
    expect(wrapper.text()).toContain('Pagina 2 di 2')
  })
})
