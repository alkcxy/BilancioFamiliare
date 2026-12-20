import { describe, it, expect, beforeEach, vi } from 'vitest'
import { mount, flushPromises } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import FilterTypes from '../views/FilterTypes.vue'
import { useTypeFilterStore } from '../stores/typeFilter'
import type { Type } from '../types'

const typeA = { id: 1, name: 'Spesa A' } as Type
const typeB = { id: 2, name: 'Stipendio' } as Type
const typeC = { id: 3, name: 'Non usada' } as Type

vi.mock('../services/typeService', () => ({
  typeService: { getList: () => Promise.resolve([typeA, typeB, typeC]) },
}))

describe('FilterTypes', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
  })

  it('lists all types when available is not given, in alphabetical order', async () => {
    const wrapper = mount(FilterTypes)
    await flushPromises()
    const labels = wrapper.findAll('label').map((l) => l.text())
    expect(labels).toEqual(['Non usada', 'Spesa A', 'Stipendio'])
  })

  it('lists the available types in alphabetical order even when given unsorted', async () => {
    const wrapper = mount(FilterTypes, { props: { available: [typeB, typeC, typeA] } })
    await flushPromises()
    const labels = wrapper.findAll('label').map((l) => l.text())
    expect(labels).toEqual(['Non usada', 'Spesa A', 'Stipendio'])
  })

  it('lists only the available types and keeps the stored check', async () => {
    const store = useTypeFilterStore()
    store.set([1])
    const wrapper = mount(FilterTypes, { props: { available: [typeA, typeB] } })
    await flushPromises()
    const inputs = wrapper.findAll('input[type="checkbox"]')
    expect(inputs).toHaveLength(2)
    expect((inputs[0].element as HTMLInputElement).checked).toBe(true)
    expect((inputs[1].element as HTMLInputElement).checked).toBe(false)
  })

  it('toggling a checkbox updates the store and emits the selected types', async () => {
    const wrapper = mount(FilterTypes, { props: { available: [typeA, typeB] } })
    await flushPromises()
    await wrapper.findAll('input[type="checkbox"]')[1].setValue(true)
    const store = useTypeFilterStore()
    expect(store.selectedTypeIds).toEqual([2])
    expect(wrapper.emitted('changed')?.at(-1)).toEqual([[typeB]])
  })
})
