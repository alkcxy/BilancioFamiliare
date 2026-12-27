import { api } from '../lib/api'
import type { RecurrenceRow } from '../types'

export const recurrenceService = {
  index(months = 12): Promise<RecurrenceRow[]> {
    return api.get<RecurrenceRow[]>(`/recurrences.json?months=${months}`)
  },

  deactivate(id: number): Promise<RecurrenceRow> {
    return api.post<RecurrenceRow>(`/recurrences/${id}/deactivate.json`, {})
  },

  update(id: number, params: {
    repeat: number
    interval?: number | null
    type?: string
    week?: string
    wday?: string
    day_of_month?: string
    last_date?: string
    amount?: string | number
  }): Promise<RecurrenceRow> {
    return api.patch<RecurrenceRow>(`/recurrences/${id}.json`, params)
  },
}
