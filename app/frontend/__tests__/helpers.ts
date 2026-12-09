import { PER_PAGE } from '../lib/cachedList'
import type { ListPage } from '../types'

// A single-page ListPage response for list-view tests.
export function pageOf<T>(items: T[], page = 1, total = items.length): ListPage<T> {
  return { items, page, per_page: PER_PAGE, total }
}
