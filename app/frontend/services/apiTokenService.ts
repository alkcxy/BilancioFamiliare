import { api } from '../lib/api'
import type { ApiToken } from '../types'

export interface ApiTokenCreated {
  id: number
  name: string
  scopes: string[]
  token: string
  expires_at: string | null
  created_at: string
}

export const apiTokenService = {
  getList: () => api.get<ApiToken[]>('/api_tokens.json'),
  post: (name: string, scopes: string[], expiresAt?: string) =>
    api.post<ApiTokenCreated>('/api_tokens.json', { name, scopes, expires_at: expiresAt || null }),
  delete: (id: number) => api.delete<void>(`/api_tokens/${id}.json`),
}
