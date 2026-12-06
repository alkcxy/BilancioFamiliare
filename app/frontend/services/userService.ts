import { api } from '../lib/api'
import { makeCachedList } from '../lib/cachedList'
import type { User } from '../types'

const listCache = makeCachedList<User>('/users.json')

export const userService = {
  getList: listCache.getList,
  get: (id: number | string) => api.get<User>(`/users/${id}.json`),
  post: (user: Partial<User> & { password?: string; password_confirmation?: string }) =>
    api.post<User>('/users.json', { user }).then((r) => { listCache.invalidate(); return r }),
  put: (id: number | string, user: Partial<User> & { password?: string; password_confirmation?: string }) =>
    api.patch<User>(`/users/${id}.json`, { user }).then((r) => { listCache.invalidate(); return r }),
}
