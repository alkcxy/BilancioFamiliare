import { computed, ref, type Ref } from 'vue'
import type { RouteLocationNormalizedLoaded } from 'vue-router'

interface SuppressService {
  suppress: (id: number | string, date: string) => Promise<{ suppressed: string[] }>
  unsuppress: (id: number | string, date: string) => Promise<{ suppressed: string[] }>
}

// Shared recurrence date-suppression logic of the operation and transfer
// forms: in create mode the suppressed dates stay local until submit; in edit
// mode (or when copying from a source master) they go through the service.
export function useSuppressedDates(options: {
  isEdit: Ref<boolean>
  route: RouteLocationNormalizedLoaded
  sourceId?: Ref<number | null>
  service: SuppressService
  errors: Ref<string[]>
}) {
  const createSuppressedDates = ref<string[]>([])
  const suppressedDates = ref<string[]>([])
  const effectiveSuppressedDates = computed(() =>
    options.isEdit.value || options.sourceId?.value ? suppressedDates.value : createSuppressedDates.value,
  )

  async function ruleDateAction(action: 'suppress' | 'unsuppress', date: string) {
    const id = options.isEdit.value ? Number(options.route.params.id) : (options.sourceId?.value ?? null)
    if (!id) {
      if (action === 'suppress') {
        if (!createSuppressedDates.value.includes(date)) createSuppressedDates.value.push(date)
      } else {
        createSuppressedDates.value = createSuppressedDates.value.filter((d) => d !== date)
      }
      return
    }
    try {
      const res = await options.service[action](id, date)
      suppressedDates.value = res.suppressed
    } catch (e) {
      options.errors.value.push(e instanceof Error ? e.message : 'Errore.')
    }
  }

  return {
    createSuppressedDates,
    suppressedDates,
    effectiveSuppressedDates,
    unsuppress: (date: string) => ruleDateAction('unsuppress', date),
    suppressDate: (date: string) => ruleDateAction('suppress', date),
  }
}
