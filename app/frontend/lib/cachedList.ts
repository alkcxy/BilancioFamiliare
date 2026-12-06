import { api } from './api'

const TTL_MS = 60_000

export function makeCachedList<T>(url: string) {
  let cache: { at: number; data: T[] } | null = null
  let pending: Promise<T[]> | null = null
  let generation = 0
  return {
    getList(): Promise<T[]> {
      if (cache && Date.now() - cache.at < TTL_MS) return Promise.resolve(cache.data)
      if (!pending) {
        const gen = generation
        pending = api
          .get<T[]>(url)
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
    invalidate() {
      cache = null
      generation++
    },
  }
}
