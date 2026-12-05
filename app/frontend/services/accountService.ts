import { api } from '../lib/api'
import type { Account } from '../types'

export const accountService = {
  getList: () => api.get<Account[]>('/accounts.json'),
  get: (id: number | string) => api.get<Account>(`/accounts/${id}.json`),
  post: (account: Partial<Account>) => api.post<Account>('/accounts.json', { account }),
  put: (id: number | string, account: Partial<Account>) => api.patch<Account>(`/accounts/${id}.json`, { account }),
  destroy: (id: number | string) => api.delete<void>(`/accounts/${id}.json`),
}
