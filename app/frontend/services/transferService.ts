import { api } from '../lib/api'
import { makePagedList } from '../lib/cachedList'
import type { Transfer } from '../types'

const listCache = makePagedList<Transfer, 'transfers'>('/transfers.json', 'transfers')

export type TransferPayload = {
  from_account_id?: number | null
  to_account_id?: number | null
  amount?: number
  account_id?: number | null
  target_balance?: number | null
  date: string
  note?: string | null
}

export const transferService = {
  getList: listCache.getList,
  getPage: listCache.getPage,
  get: (id: number | string) => api.get<Transfer>(`/transfers/${id}.json`),
  post: (t: TransferPayload) => api.post<Transfer>('/transfers.json', { transfer: t }).then((r) => { listCache.invalidate(); return r }),
  put: (id: number | string, t: Partial<TransferPayload>) => api.patch<Transfer>(`/transfers/${id}.json`, { transfer: t }).then((r) => { listCache.invalidate(); return r }),
  destroy: (id: number | string) => api.delete<void>(`/transfers/${id}.json`).then(() => { listCache.invalidate() }),
}
