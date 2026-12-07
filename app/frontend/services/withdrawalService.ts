import { api } from '../lib/api'
import type { IncomeCandidate, Withdrawal, WithdrawalListPage } from '../types'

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
  getList: (userId?: number, page = 1) => {
    const params = new URLSearchParams({ page: String(page), per_page: '30' })
    if (userId != null) params.set('user_id', String(userId))
    return api.get<WithdrawalListPage>(`/withdrawals.json?${params.toString()}`)
  },
  getAll: (page = 1) => api.get<WithdrawalListPage>(`/withdrawals/all.json?page=${page}&per_page=30`),
  getArchive: (page = 1) => api.get<WithdrawalListPage>(`/withdrawals/archive.json?page=${page}&per_page=30`),
  // every open withdrawal across all pages, for consumers that need the full
  // list (the operation form's cash picker)
  getListAllPages: async (userId?: number): Promise<Withdrawal[]> => {
    const first = await withdrawalService.getList(userId, 1)
    const all = [...first.withdrawals]
    const pages = Math.ceil(first.total / first.per_page)
    for (let p = 2; p <= pages; p++) {
      all.push(...(await withdrawalService.getList(userId, p)).withdrawals)
    }
    return all
  },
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
