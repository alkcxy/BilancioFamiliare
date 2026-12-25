import { api } from '../lib/api'
import { makePagedList } from '../lib/cachedList'
import type { CalendarTransfer, Transfer } from '../types'

const listCache = makePagedList<Transfer, 'transfers'>('/transfers.json', 'transfers')

export type TransferPayload = (
  | { from_account_id: number | null; to_account_id: number | null; amount: number }
  | { account_id: number; target_balance: number }
) & {
  date: string
  note?: string | null
  type_id?: number | null
  user_id?: number | null
  repeat?: number
  interval_repeat?: number
  type_repeat?: string
  week_repeat?: string
  wday_repeat?: string
  last_date_repeat?: string
  day_of_month_repeat?: string
  suppressed_dates?: string[]
}

export const transferService = {
  getList: listCache.getList,
  getPage: listCache.getPage,
  get: (id: number | string) => api.get<Transfer>(`/transfers/${id}.json`),
  post: (t: TransferPayload) => api.post<Transfer>('/transfers.json', { transfer: t }).then((r) => { listCache.invalidate(); return r }),
  put: (id: number | string, t: TransferPayload) => api.patch<Transfer>(`/transfers/${id}.json`, { transfer: t }).then((r) => { listCache.invalidate(); return r }),
  destroy: (id: number | string) => api.delete<void>(`/transfers/${id}.json`).then(() => { listCache.invalidate() }),
  realize: (id: number | string, date: string) => api.post<Transfer>(`/transfers/${id}/realize.json?date=${date}`, {}).then((r) => { listCache.invalidate(); return r }),
  suppress: (id: number | string, date: string) => api.post<{ operation_id: number; suppressed: string[] }>(`/transfers/${id}/suppress.json?date=${date}`, {}).then((r) => { listCache.invalidate(); return r }),
  unsuppress: (id: number | string, date: string) => api.post<{ operation_id: number; suppressed: string[] }>(`/transfers/${id}/unsuppress.json?date=${date}`, {}).then((r) => { listCache.invalidate(); return r }),
  calendarMonth: (year: number, month: number) => api.get<CalendarTransfer[]>(`/transfers/calendar/${year}/${month}.json`),
  calendarYear: (year: number) => api.get<CalendarTransfer[]>(`/transfers/calendar/year/${year}.json`),
}
