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

  it('shows the uncategorized transfers checkbox only with the prop and keeps it in the payload', async () => {
    const plain = mount(FilterTypes)
    await flushPromises()
    expect(plain.find('#t-uncategorized-transfers').exists()).toBe(false)
    plain.unmount()

    const wrapper = mount(FilterTypes, { props: { withUncategorizedTransfers: true } })
    await flushPromises()
    const box = wrapper.find('#t-uncategorized-transfers')
    expect(box.exists()).toBe(true)

    await box.setValue(true)
    const store = useTypeFilterStore()
    expect(store.selectedTypeIds).toEqual([-1])
    const first = wrapper.emitted('changed')?.at(-1)?.[0] as Type[]
    expect(first.map((t) => t.id)).toEqual([-1])

    // toggling a category afterwards must not drop the sentinel from the payload
    await wrapper.find('#t1').setValue(true)
    expect([...store.selectedTypeIds].sort((a, b) => a - b)).toEqual([-1, 1])
    const second = wrapper.emitted('changed')?.at(-1)?.[0] as Type[]
    expect(second.map((t) => t.id).sort((a, b) => a - b)).toEqual([-1, 1])
    wrapper.unmount()
  })
})
