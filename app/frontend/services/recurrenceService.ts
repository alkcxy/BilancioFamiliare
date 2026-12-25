import { api } from '../lib/api'
import type { RecurrenceRow } from '../types'

export const recurrenceService = {
  index(months = 12): Promise<RecurrenceRow[]> {
    return api.get<RecurrenceRow[]>(`/recurrences.json?months=${months}`)
  },

  deactivate(id: number): Promise<RecurrenceRow> {
    return api.post<RecurrenceRow>(`/recurrences/${id}/deactivate.json`, {})
  },
}
