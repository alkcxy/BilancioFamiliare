import { api } from './api'
import type { ListPage } from '../types'

const TTL_MS = 60_000

interface RawPage<T> extends Record<string, T[]> {
  page: number
  per_page: number
  total: number
}

// A paginated list endpoint (GET url?page=N&per_page=30 -> { page, per_page,
// total, <collectionKey>: [...] }). getList() fetches every page once and caches
// the full array for form pickers; getPage() fetches a single page for list views.
export function makePagedList<T>(url: string, collectionKey: string) {
  let cache: { at: number; data: T[] } | null = null
  let pending: Promise<T[]> | null = null
  let generation = 0
  const pageUrl = (page: number) => `${url}?page=${page}&per_page=30`

  async function fetchAll(): Promise<T[]> {
    const first = await api.get<RawPage<T>>(pageUrl(1))
    const all = [...first[collectionKey]]
    const pages = Math.ceil(first.total / first.per_page)
    for (let p = 2; p <= pages; p++) {
      const res = await api.get<RawPage<T>>(pageUrl(p))
      all.push(...res[collectionKey])
    }
    return all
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
    getPage(page: number): Promise<ListPage<T>> {
      return api.get<RawPage<T>>(pageUrl(page)).then((res) => ({
        items: res[collectionKey],
        page: res.page,
        per_page: res.per_page,
        total: res.total,
      }))
    },
    invalidate() {
      cache = null
      generation++
    },
  }
}
