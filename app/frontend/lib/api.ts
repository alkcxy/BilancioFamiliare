import { useAuthStore } from '../stores/auth'
import { router } from '../router'

type HttpMethod = 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE'

async function request<T>(method: HttpMethod, url: string, body?: unknown): Promise<T> {
  const auth = useAuthStore()
  const headers: Record<string, string> = { 'Content-Type': 'application/json' }
  if (auth.token) headers['Authorization'] = `Bearer ${auth.token}`

  const response = await fetch(url, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  })

  if (response.status === 401) {
    auth.clearToken()
    router.push('/login')
    throw new Error('Not authorized')
  }

  if (!response.ok) {
    // Read the body once and turn known error shapes into a readable message
    let message = `HTTP ${response.status}`
    try {
      const body: unknown = await response.json()
      if (body && typeof body === 'object') {
        const record = body as Record<string, unknown>
        if (Array.isArray(record.errors)) {
          message = record.errors.join(', ')
        } else if (typeof record.error === 'string') {
          message = record.error
        } else {
          const flat = Object.values(record).flat().filter((v): v is string => typeof v === 'string')
          if (flat.length) message = flat.join(', ')
        }
      }
    } catch {
      // body was not JSON (e.g. an HTML error page): make server errors actionable
      if (response.status >= 500) {
        message = `Errore del server (HTTP ${response.status}): riprova tra poco; se persiste, controlla i log del server.`
      }
    }
    throw new Error(message)
  }

  if (response.status === 204 || response.headers.get('content-length') === '0') {
    return undefined as T
  }

  return response.json() as Promise<T>
}

export const api = {
  get: <T>(url: string) => request<T>('GET', url),
  post: <T>(url: string, body: unknown) => request<T>('POST', url, body),
  patch: <T>(url: string, body: unknown) => request<T>('PATCH', url, body),
  delete: <T>(url: string) => request<T>('DELETE', url),
}
