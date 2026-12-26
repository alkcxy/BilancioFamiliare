import { api } from './api'
import type { ListPage } from '../types'

const TTL_MS = 60_000

export const PER_PAGE = 30

type RawPage<T, K extends string> = { page: number; per_page: number; total: number } & Record<K, T[]>

// Fetches every page of a paginated endpoint through getPage.
export async function fetchAllPages<T>(getPage: (page: number) => Promise<ListPage<T>>): Promise<T[]> {
  const first = await getPage(1)
  const all = [...first.items]
  const pages = Math.ceil(first.total / first.per_page)
  for (let p = 2; p <= pages; p++) {
    all.push(...(await getPage(p)).items)
  }
  return all
}

// A paginated list endpoint (GET url?page=N&per_page=30 -> { page, per_page,
// total, <collectionKey>: [...] }). getList() fetches every page once and caches
// the full array for form pickers; getPage() fetches a single page for list views.
export function makePagedList<T, K extends string>(url: string, collectionKey: K) {
  let cache: { at: number; data: T[] } | null = null
  let pending: Promise<T[]> | null = null
  let generation = 0
  const pageUrl = (page: number, q?: string) => {
    const params = new URLSearchParams({ page: String(page), per_page: String(PER_PAGE) })
    if (q) params.set('q', q)
    return `${url}?${params.toString()}`
  }
  const getPage = (page: number, q?: string): Promise<ListPage<T>> =>
    api.get<RawPage<T, K>>(pageUrl(page, q)).then((res) => ({
      items: res[collectionKey],
      page: res.page,
      per_page: res.per_page,
      total: res.total,
    }))

  async function fetchAll(): Promise<T[]> {
    return fetchAllPages(getPage)
  }

  return {
    getList(): Promise<T[]> {
      if (cache && Date.now() - cache.at < TTL_MS) return Promise.resolve(cache.data)
      if (!pending) {
        const gen = generation
        pending = fetchAll()
          .then((data) => {
            // a mutation during the request invalidates the result: do not cache it
            if (gen === generation) cache = { at: Date.now(), data }
            return data
          })
          .finally(() => {
            pending = null
          })
      }
      return pending
    },
    getPage,
    invalidate() {
      cache = null
      generation++
    },
  }
}
