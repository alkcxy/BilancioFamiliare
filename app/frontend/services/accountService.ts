import { api } from '../lib/api'
import { makePagedList } from '../lib/cachedList'
import type { Account, AccountSummary, AccountMovement } from '../types'

const listCache = makePagedList<Account, 'accounts'>('/accounts.json', 'accounts')

export const accountService = {
  getList: listCache.getList,
  getPage: listCache.getPage,
  summary: () => api.get<AccountSummary>('/accounts/summary.json'),
  movements: (id: number | string) => api.get<{ account: Account; movements: AccountMovement[] }>(`/accounts/${id}/movements.json`).then((r) => r.movements),
  get: (id: number | string) => api.get<Account>(`/accounts/${id}.json`),
  post: (account: Partial<Account>) => api.post<Account>('/accounts.json', { account }).then((r) => { listCache.invalidate(); return r }),
  put: (id: number | string, account: Partial<Account>) => api.patch<Account>(`/accounts/${id}.json`, { account }).then((r) => { listCache.invalidate(); return r }),
  destroy: (id: number | string) => api.delete<void>(`/accounts/${id}.json`).then((r) => { listCache.invalidate(); return r }),
}
