import { api } from '../lib/api'
import { fetchAllPages, PER_PAGE } from '../lib/cachedList'
import type { IncomeCandidate, ListPage, Withdrawal } from '../types'

function pageOf<T>(key: string, url: string): Promise<ListPage<T>> {
  return api.get<{ page: number; per_page: number; total: number } & Record<string, T[]>>(url).then((res) => ({
    items: res[key],
    page: res.page,
    per_page: res.per_page,
    total: res.total,
  }))
}

interface WithdrawalPayload {
  date: string
  user_id: number
  amount: number
  note?: string
  complete?: boolean
  archive?: boolean
  account_id?: number | null
}

export const withdrawalService = {
  getList: (userId?: number, page = 1): Promise<ListPage<Withdrawal>> => {
    const params = new URLSearchParams({ page: String(page), per_page: String(PER_PAGE) })
    if (userId != null) params.set('user_id', String(userId))
    return pageOf<Withdrawal>('withdrawals', `/withdrawals.json?${params.toString()}`)
  },
  getAll: (page = 1) => pageOf<Withdrawal>('withdrawals', `/withdrawals/all.json?page=${page}&per_page=${PER_PAGE}`),
  getArchive: (page = 1) => pageOf<Withdrawal>('withdrawals', `/withdrawals/archive.json?page=${page}&per_page=${PER_PAGE}`),
  // every open withdrawal across all pages, for consumers that need the full
  // list (the operation form's cash picker)
  getListAllPages: (userId?: number): Promise<Withdrawal[]> => fetchAllPages((p) => withdrawalService.getList(userId, p)),
  incomeCandidates: (userId: number, amount: number, operationId?: number | null) => {
    const params = new URLSearchParams({ user_id: String(userId), amount: String(amount) })
    if (operationId != null) params.set('operation_id', String(operationId))
    return api.get<IncomeCandidate[]>(`/withdrawals/income_candidates.json?${params.toString()}`)
  },
  get: (id: number | string) => api.get<Withdrawal>(`/withdrawals/${id}.json`),
  post: (w: WithdrawalPayload) => api.post<Withdrawal>('/withdrawals.json', { withdrawal: w }),
  put: (id: number | string, w: WithdrawalPayload) =>
    api.patch<Withdrawal>(`/withdrawals/${id}.json`, { withdrawal: w }),
  archive: (id: number | string) =>
    api.patch<Withdrawal>(`/withdrawals/${id}.json`, { withdrawal: { archive: true, complete: true } }),
  destroy: (id: number | string) => api.delete<void>(`/withdrawals/${id}.json`),
}
