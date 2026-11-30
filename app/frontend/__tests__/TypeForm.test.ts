import { describe, it, expect, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import TypeForm from '../views/types/TypeForm.vue'
import { typeService } from '../services/typeService'

const mocks = vi.hoisted(() => ({ post: vi.fn().mockResolvedValue({ id: 7 }) }))

vi.mock('../services/typeService', () => ({
  typeService: {
    getList: () => Promise.resolve([]),
    get: () => Promise.resolve({}),
    post: mocks.post,
    put: vi.fn(),
  },
}))

vi.mock('vue-router', () => ({
  useRouter: () => ({ push: vi.fn() }),
  useRoute: () => ({ params: {}, query: {} }),
}))

async function mountForm() {
  const wrapper = mount(TypeForm)
  await flushPromises()
  await wrapper.find('#type-name').setValue('Test')
  return wrapper
}

describe('TypeForm disabled checkbox', () => {
  it('sends disabled=false when the checkbox is not checked', async () => {
    const wrapper = await mountForm()
    await wrapper.find('form').trigger('submit.prevent')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledWith(expect.objectContaining({ disabled: false }))
  })

  it('sends disabled=true when the checkbox is checked', async () => {
    mocks.post.mockClear()
    const wrapper = await mountForm()
    await wrapper.find('#type-disabled').setValue(true)
    await wrapper.find('form').trigger('submit.prevent')
    await flushPromises()
    expect(mocks.post).toHaveBeenCalledWith(expect.objectContaining({ disabled: true }))
  })
})
