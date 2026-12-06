import { api } from '../lib/api'
import { useOperationsStore } from '../stores/operations'
import type { ChartDatasets, Operation, MaxEntry, OperationType, PeriodSummary, SpendingLimitStatus, SpendingVsIncome } from '../types'

export interface OperationPayload {
  date: string
  type_id: number
  user_id: number
  account_id?: number | null
  sign: '+' | '-'
  amount: number
  note?: string
  raw_note?: string
  withdrawal_ids?: number[]
  repeat?: 0 | 1
  interval_repeat?: number | string
  type_repeat?: string
  wday_repeat?: string
  week_repeat?: string
  last_date_repeat?: string
  day_of_month_repeat?: number | string
}

let maxPromise: Promise<MaxEntry[]> | null = null
const yearPromises = new Map<number, Promise<Operation[]>>()

export const operationService = {
  getMax(): Promise<MaxEntry[]> {
    const store = useOperationsStore()
    if (store.maxLoaded) return Promise.resolve(store.maxByYear)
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

  periodSummary: (year: number, month?: number) =>
    api.get<PeriodSummary>(month ? `/operations/period_summary/${year}/${month}.json` : `/operations/period_summary/${year}.json`),

  chartData: (years: number[], typeIds?: number[]) =>
    api.get<ChartDatasets>(
      `/operations/chart_data.json?years=${years.join(',')}${typeIds?.length ? `&type_ids=${typeIds.join(',')}` : ''}`,
    ),

  spendingLimitStatus: (params: { type_id: number; date: string; amount: number; sign: '+' | '-'; exclude_id?: number | null }) =>
    api.get<SpendingLimitStatus>(
      `/operations/spending_limit_status.json?type_id=${params.type_id}&date=${params.date}&amount=${params.amount}&sign=${params.sign}${params.exclude_id != null ? `&exclude_id=${params.exclude_id}` : ''}`,
    ),

  async getList(key?: string): Promise<Operation[]> {
    const store = useOperationsStore()
    await this.getMax()
    const url = key ? `/operations.json?q=${encodeURIComponent(key)}` : '/operations.json'
    const ops = await api.get<Operation[]>(url)
    if (!key) {
      const store = useOperationsStore()
      const byYear = new Map<number, Operation[]>()
      for (const op of ops) {
        if (!byYear.has(op.year)) byYear.set(op.year, [])
        byYear.get(op.year)!.push(op)
      }
      byYear.forEach((yearOps, year) => store.setYear(year, yearOps))
    }
    return ops
  },

  get: (id: number | string) => api.get<Operation>(`/operations/${id}.json`),

  post: (op: OperationPayload) => api.post<Operation>('/operations.json', { operation: op }),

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
