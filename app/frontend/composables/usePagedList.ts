import { ref, computed, type Ref } from 'vue'
import { PER_PAGE } from '../lib/cachedList'
import type { ListPage } from '../types'

// Shared state for paginated list views: the loader fetches one page,
// load() refreshes the current page, goTo() moves to another page.
export function usePagedList<T>(loader: (page: number) => Promise<ListPage<T>>) {
  const items: Ref<T[]> = ref([])
  const page = ref(1)
  const perPage = ref(PER_PAGE)
  const total = ref(0)
  const totalPages = computed(() => Math.max(1, Math.ceil(total.value / perPage.value)))

  // Live search fires overlapping loads: a stale response must not overwrite
  // the results of a newer request.
  let seq = 0

  async function load() {
    const my = ++seq
    const res = await loader(page.value)
    if (my !== seq) return
    items.value = res.items
    total.value = res.total
    page.value = res.page
    perPage.value = res.per_page
  }

  async function goTo(p: number) {
    if (p < 1 || p > totalPages.value || p === page.value) return
    page.value = p
    await load()
  }

  return { items, page, perPage, total, totalPages, load, goTo }
}
