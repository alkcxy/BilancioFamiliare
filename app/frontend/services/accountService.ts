import { api } from '../lib/api'
import { makePagedList } from '../lib/cachedList'
import type { Account, AccountSummary, AccountMovement, AccountFlows } from '../types'

const listCache = makePagedList<Account, 'accounts'>('/accounts.json', 'accounts')

export const accountService = {
  getList: listCache.getList,
  getPage: listCache.getPage,
  summary: (opts: { account_ids?: number[] } = {}) => {
    const q = new URLSearchParams()
    if (opts.account_ids?.length) q.set('account_ids', opts.account_ids.join(','))
    const qs = q.toString()
    return api.get<AccountSummary>(`/accounts/summary.json${qs ? `?${qs}` : ''}`)
  },
  flows: (opts: { year: number; month?: number }) => {
    const q = new URLSearchParams({ year: String(opts.year) })
    if (opts.month) q.set('month', String(opts.month))
    return api.get<AccountFlows>(`/accounts/flows.json?${q.toString()}`)
  },
  movements: (id: number | string) => api.get<{ account: Account; movements: AccountMovement[] }>(`/accounts/${id}/movements.json`).then((r) => r.movements),
  balance: (id: number | string, opts: { as_of?: string; except_transfer_id?: number | string } = {}) => {
    const q = new URLSearchParams()
    if (opts.as_of) q.set('as_of', opts.as_of)
    if (opts.except_transfer_id !== undefined && opts.except_transfer_id !== null && opts.except_transfer_id !== '') q.set('except_transfer_id', String(opts.except_transfer_id))
    const qs = q.toString()
    return api.get<{ account_id: number; as_of: string; balance: number }>(`/accounts/${id}/balance.json${qs ? `?${qs}` : ''}`)
  },
  get: (id: number | string) => api.get<Account>(`/accounts/${id}.json`),
  post: (account: Partial<Account>) => api.post<Account>('/accounts.json', { account }).then((r) => { listCache.invalidate(); return r }),
  put: (id: number | string, account: Partial<Account>) => api.patch<Account>(`/accounts/${id}.json`, { account }).then((r) => { listCache.invalidate(); return r }),
  destroy: (id: number | string) => api.delete<void>(`/accounts/${id}.json`).then((r) => { listCache.invalidate(); return r }),
}
