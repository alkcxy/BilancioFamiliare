import { api } from '../lib/api'
import { makePagedList } from '../lib/cachedList'
import type { Type } from '../types'

const listCache = makePagedList<Type, 'types'>('/types.json', 'types')

export const typeService = {
  getList: listCache.getList,
  getPage: listCache.getPage,
  get: (id: number | string) => api.get<Type>(`/types/${id}.json`),
  post: (type: Partial<Type>) => api.post<Type>('/types.json', { type }).then((r) => { listCache.invalidate(); return r }),
  put: (id: number | string, type: Partial<Type>) => api.patch<Type>(`/types/${id}.json`, { type }).then((r) => { listCache.invalidate(); return r }),
  destroy: (id: number | string) => api.delete<void>(`/types/${id}.json`).then((r) => { listCache.invalidate(); return r }),
}
