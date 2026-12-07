import { api } from '../lib/api'
import type { IncomeCandidate, Withdrawal } from '../types'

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
  getList: (userId?: number) =>
    api.get<Withdrawal[]>(userId != null ? `/withdrawals.json?user_id=${userId}` : '/withdrawals.json'),
  getAll: () => api.get<Withdrawal[]>('/withdrawals/all.json'),
  getArchive: () => api.get<Withdrawal[]>('/withdrawals/archive.json'),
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
