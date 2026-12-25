import { api } from '../lib/api'
import { PER_PAGE } from '../lib/cachedList'
import { useOperationsStore } from '../stores/operations'
import type { ChartDatasets, ListPage, Operation, MaxEntry, PeriodSummary, SpendingLimitStatus, SpendingVsIncome, Forecast } from '../types'

export interface OperationPayload {
  date: string
  type_id: number
  user_id: number
  account_id?: number | null
  sign: '+' | '-'
  amount: number
  note?: string
  raw_note?: string
  source_operation_id?: number
  repeat?: 0 | 1
  interval_repeat?: number | string
  type_repeat?: string
  wday_repeat?: string
  week_repeat?: string
  last_date_repeat?: string
  day_of_month_repeat?: number | string
  suppressed_dates?: string[]
}

let maxPromise: Promise<MaxEntry[]> | null = null
const yearPromises = new Map<number, Promise<Operation[]>>()

export const operationService = {
  getMax(): Promise<MaxEntry[]> {
    const store = useOperationsStore()
    // always refetch: the max stamp is the staleness check for the year cache,
    // so it must reflect the server now, not the session start
    if (!maxPromise) {
      maxPromise = api
        .get<MaxEntry[]>('/operations/max.json')
        .then((data) => {
          store.setMax(data)
          return data
        })
        .finally(() => {
          maxPromise = null
        })
    }
    return maxPromise
  },

  spendingVsIncome: () => api.get<SpendingVsIncome>('/operations/spending_vs_income.json'),

  forecast: () => api.get<Forecast>('/operations/forecast.json'),

  periodSummary: (year: number, month?: number) =>
    api.get<PeriodSummary>(month ? `/operations/period_summary/${year}/${month}.json` : `/operations/period_summary/${year}.json`),

  chartData: (years: number[], typeIds?: number[], month?: number, uncategorized = false) =>
    api.get<ChartDatasets>(
      `/operations/chart_data.json?years=${years.join(',')}${typeIds?.length ? `&type_ids=${typeIds.join(',')}` : ''}${month ? `&month=${month}` : ''}${uncategorized ? '&uncategorized=1' : ''}`,
    ),

  spendingLimitStatus: (params: { type_id: number; date: string; amount: number; sign: '+' | '-'; exclude_id?: number | null; from_account_id?: number | null; to_account_id?: number | null }) =>
    api.get<SpendingLimitStatus>(
      `/operations/spending_limit_status.json?type_id=${params.type_id}&date=${params.date}&amount=${params.amount}&sign=${params.sign}${params.exclude_id != null ? `&exclude_id=${params.exclude_id}` : ''}${params.from_account_id != null ? `&from_account_id=${params.from_account_id}` : ''}${params.to_account_id != null ? `&to_account_id=${params.to_account_id}` : ''}`,
    ),

  async getList(key?: string, page = 1): Promise<ListPage<Operation>> {
    const params = new URLSearchParams({ page: String(page), per_page: String(PER_PAGE) })
    if (key) params.set('q', key)
    const res = await api.get<{ page: number; per_page: number; total: number; operations: Operation[] }>(`/operations.json?${params.toString()}`)
    return { items: res.operations, page: res.page, per_page: res.per_page, total: res.total }
  },

  get: (id: number | string) => api.get<Operation>(`/operations/${id}.json`),

  post: (op: OperationPayload) => api.post<Operation>('/operations.json', { operation: op }),

  realize: (id: number | string, date: string) => api.post<Operation>(`/operations/${id}/realize.json?date=${date}`, {}),

  suppress: (id: number | string, date: string) => api.post<{ operation_id: number; suppressed: string[] }>(`/operations/${id}/suppress.json?date=${date}`, {}),

  unsuppress: (id: number | string, date: string) => api.post<{ operation_id: number; suppressed: string[] }>(`/operations/${id}/unsuppress.json?date=${date}`, {}),

  bulkCreate: (ops: OperationPayload[]) =>
    api.post<{
      created: number
      operations: { id: number; date: string; note: string; amount: number; sign: string; type: { name: string }; user: { name: string } }[]
    }>('/operations/bulk.json', { operations: ops }),

  put: (id: number | string, op: OperationPayload) =>
    api.patch<Operation>(`/operations/${id}.json`, { operation: op }),

  destroy: (id: number | string) => api.delete<void>(`/operations/${id}.json`).then(() => {
    useOperationsStore().removeOperation(Number(id))
  }),

  async month(year: number, month: number): Promise<Operation[]> {
    const ops = await this.year(year)
    return ops.filter((o) => o.month === month)
  },

  async year(year: number): Promise<Operation[]> {
    const store = useOperationsStore()
    await this.getMax()
    if (store.isFresh(year)) return store.getYear(year) ?? []
    // dedup in-flight: parallel callers (multiple watchers/components on mount)
    // share one request instead of firing one GET per caller
    let pending = yearPromises.get(year)
    if (!pending) {
      // snapshot the max before fetching: if a cable event changes it while
      // the request is in flight, the response is stale and must not overwrite
      // the store nor stamp freshMax with the new max on old data
      const maxAtStart = store.maxOf(year)
      pending = api
        .get<Operation[]>(`/operations/year/${year}.json`)
        .then((ops) => {
          if (store.maxOf(year) !== maxAtStart) {
            store.invalidateYear(year)
            return store.getYear(year) ?? []
          }
          store.setYear(year, ops)
          return ops
        })
        .finally(() => {
          yearPromises.delete(year)
        })
      yearPromises.set(year, pending)
    }
    return pending
  },

}
