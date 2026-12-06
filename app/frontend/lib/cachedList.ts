import { api } from './api'

const TTL_MS = 60_000

export function makeCachedList<T>(url: string) {
  let cache: { at: number; data: T[] } | null = null
  return {
    getList(): Promise<T[]> {
      if (cache && Date.now() - cache.at < TTL_MS) return Promise.resolve(cache.data)
      return api.get<T[]>(url).then((data) => {
        cache = { at: Date.now(), data }
        return data
      })
    },
    invalidate() {
      cache = null
    },
  }
}
