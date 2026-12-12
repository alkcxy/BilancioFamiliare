import { defineStore } from 'pinia'
import { ref } from 'vue'
import type { Operation, MaxEntry, CablePayload } from '../types'

export const useOperationsStore = defineStore('operations', () => {
  const byYear = ref<Map<number, Operation[]>>(new Map())
  const maxByYear = ref<MaxEntry[]>([])
  const freshMax = ref<Map<number, number>>(new Map())
  const maxLoaded = ref(false)
  // bumped on every cable update and on real max changes after the initial
  // load: watchers reload summaries/charts on version, not on maxByYear
  // (an update keeps the same max)
  const version = ref(0)

  function maxOf(year: number): number {
    return maxByYear.value.find((e) => e.year === year)?.max ?? 0
  }

  function setYear(year: number, operations: Operation[]) {
    byYear.value.set(
      year,
      operations.filter((o) => o.year === year).sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0)),
    )
    freshMax.value.set(year, maxOf(year))
  }

  function getYear(year: number): Operation[] | undefined {
    return byYear.value.get(year)
  }

  function isFresh(year: number): boolean {
    return byYear.value.has(year) && freshMax.value.get(year) === maxOf(year)
  }

  function setMax(entries: MaxEntry[]) {
    // keep the same reference when nothing changed, so watchers do not refire
    if (JSON.stringify(entries) === JSON.stringify(maxByYear.value)) return
    // the initial population (empty -> filled) must not bump version: the
    // first load is already running and would reload everything twice
    const wasPopulated = maxLoaded.value
    maxByYear.value = entries
    maxLoaded.value = true
    if (wasPopulated) version.value++
  }

  function invalidateYear(year: number) {
    freshMax.value.delete(year)
  }

  function applyUpdate(data: CablePayload) {
    const year = data.year ?? (Array.isArray(data.message) ? data.message[0]?.year : data.message?.year)
    if (!year) return
    version.value++

    if (data.max) {
      const existing = maxByYear.value.find((e) => e.year === year)
      if (existing) {
        const next = maxByYear.value.map((entry) =>
          entry.year === year && entry.max < data.max
            ? { ...entry, max: data.max, id: data.method === 'create' ? (data.message as Operation).id : entry.id }
            : entry,
        )
        // same reference when nothing changed, so watchers on maxByYear do not refire
        if (JSON.stringify(next) !== JSON.stringify(maxByYear.value)) maxByYear.value = next
      } else {
        // new year seen for the first time: add the entry so maxOf(year) works
        maxByYear.value = [...maxByYear.value, { year, max: data.max, id: (data.message as Operation)?.id ?? 0 }]
      }
    }

    const messages = (Array.isArray(data.message) ? data.message : [data.message]).filter(Boolean)

    if (data.method === 'destroy') {
      messages.forEach((msg) => removeOperation(msg.id))
      freshMax.value.set(year, maxOf(year))
    } else if (messages.length) {
      // an update can move an operation to another year: drop it everywhere
      // before re-adding it to the target year
      messages.forEach((msg) => removeOperation(msg.id))
      if (byYear.value.has(year)) {
        const ops = [...(byYear.value.get(year) ?? [])]
        messages.forEach((msg) => {
          msg.amount = parseFloat(msg.amount as unknown as string)
          ops.push(msg)
        })
        setYear(year, ops)
      }
      // planned occurrences are computed server-side inside the year payload:
      // when a master with a recurrence rule changes, the year must be refetched
      if (messages.some((m) => m.has_recurrence_rule)) invalidateYear(year)
    } else {
      // no message (e.g. bulk_create): the data changed but max may be equal
      // (same-second updated_at) — force a refetch on next year() call
      invalidateYear(year)
    }
  }

  function removeOperation(id: number) {
    byYear.value.forEach((ops, year) => {
      const filtered = ops.filter((o) => o.id !== id)
      if (filtered.length !== ops.length) byYear.value.set(year, filtered)
    })
  }

  return { byYear, maxByYear, maxLoaded, version, maxOf, setYear, getYear, isFresh, setMax, invalidateYear, applyUpdate, removeOperation }
})
