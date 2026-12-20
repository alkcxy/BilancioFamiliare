<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { apiTokenService } from '../services/apiTokenService'
import type { ApiToken } from '../types'

const SCOPE_GROUPS = [
  { key: 'operations', label: 'Operazioni', scopes: ['operations:create', 'operations:update', 'operations:read'] },
  { key: 'types', label: 'Categorie', scopes: ['types:create', 'types:update', 'types:read'] },
  { key: 'accounts', label: 'Conti', scopes: ['accounts:create', 'accounts:update', 'accounts:read'] },
  { key: 'transfers', label: 'Trasferimenti', scopes: ['transfers:create', 'transfers:update', 'transfers:read'] },
  { key: 'withdrawals', label: 'Prelievi', scopes: ['withdrawals:create', 'withdrawals:update', 'withdrawals:read'] },
  { key: 'users', label: 'Utenti', scopes: ['users:read'] },
]
const ALL_SCOPES = SCOPE_GROUPS.flatMap((g) => g.scopes)
const READ_SCOPES = ['operations:read', 'types:read', 'users:read', 'withdrawals:read']

const tokens = ref<ApiToken[]>([])
const name = ref('')
const selectedScopes = ref<string[]>([...READ_SCOPES])

const allSelected = computed(() => ALL_SCOPES.every((s) => selectedScopes.value.includes(s)))

function toggleAll() {
  selectedScopes.value = allSelected.value ? [] : [...ALL_SCOPES]
}

function groupState(group: { scopes: string[] }): 'all' | 'some' | 'none' {
  const n = group.scopes.filter((s) => selectedScopes.value.includes(s)).length
  return n === 0 ? 'none' : n === group.scopes.length ? 'all' : 'some'
}

function toggleGroup(group: { scopes: string[] }) {
  const selected = new Set(selectedScopes.value)
  if (groupState(group) === 'all') {
    group.scopes.forEach((s) => selected.delete(s))
  } else {
    group.scopes.forEach((s) => selected.add(s))
  }
  selectedScopes.value = [...selected]
}
const createdToken = ref<string | null>(null)
const copied = ref(false)
const error = ref('')
const expiresAt = ref('')

function isExpired(t: ApiToken): boolean {
  return !!t.expires_at && new Date(t.expires_at).getTime() <= Date.now()
}

function formatExpiry(t: ApiToken): string {
  return t.expires_at ? new Date(t.expires_at).toLocaleDateString('it-IT') : 'mai'
}

onMounted(async () => {
  try {
    tokens.value = await apiTokenService.getList()
  } catch (e) {
    error.value = (e as Error).message
  }
})

async function create() {
  error.value = ''
  createdToken.value = null
  if (!name.value.trim()) {
    error.value = 'Inserisci un nome per il token.'
    return
  }
  try {
    const res = await apiTokenService.post(name.value.trim(), [...selectedScopes.value], expiresAt.value || undefined)
    createdToken.value = res.token
    tokens.value = [
      { id: res.id, name: res.name, scopes: res.scopes, last_used_at: null, revoked_at: null, expires_at: res.expires_at, created_at: res.created_at },
      ...tokens.value,
    ]
    name.value = ''
    expiresAt.value = ''
  } catch (e) {
    error.value = (e as Error).message
  }
}

async function revoke(id: number) {
  if (!confirm('Revocare questo token? Le AI che lo usano smetteranno subito di funzionare.')) return
  try {
    await apiTokenService.delete(id)
    const t = tokens.value.find((t) => t.id === id)
    if (t) t.revoked_at = new Date().toISOString()
  } catch (e) {
    error.value = (e as Error).message
  }
}

async function copyToken() {
  if (!createdToken.value) return
  let ok: boolean
  try {
    await navigator.clipboard.writeText(createdToken.value)
    ok = true
  } catch {
    const ta = document.createElement('textarea')
    ta.value = createdToken.value
    ta.style.position = 'fixed'
    ta.style.opacity = '0'
    document.body.appendChild(ta)
    ta.select()
    ok = document.execCommand('copy')
    ta.remove()
  }
  copied.value = ok
  if (ok) setTimeout(() => { copied.value = false }, 2000)
}
</script>

<template>
  <div>
    <h1>API Token</h1>
    <p class="text-muted">
      Token personali per far registrare operazioni a un assistente AI
      (endpoint <code>POST /api/v1/operations</code>, vedi
      <a href="https://github.com/alkcxy/BilancioFamiliare/blob/master/docs/api-operations.md" target="_blank" rel="noopener"><code>docs/api-operations.md</code></a>
      nel repo). Il token in chiaro viene mostrato una sola volta alla creazione.
    </p>

    <div v-if="error" class="alert alert-danger">{{ error }}</div>

    <div class="card mb-3">
      <div class="card-body">
        <div class="mb-3">
          <label for="token-name" class="form-label fw-semibold">Nome del token</label>
          <input id="token-name" v-model="name" class="form-control" placeholder="Nome (es. Mistral)" />
        </div>
        <div class="mb-3">
          <label for="token-expires" class="form-label fw-semibold">Scadenza (opzionale)</label>
          <input id="token-expires" v-model="expiresAt" type="date" class="form-control" />
          <div class="form-text">Lascia vuoto per un token che non scade mai. Valido fino a fine del giorno scelto.</div>
        </div>
        <div class="mb-2">
            <div class="form-check mb-2">
              <input id="scope-all" type="checkbox" class="form-check-input"
                :checked="allSelected" @change="toggleAll" />
              <label for="scope-all" class="form-check-label fw-bold">Tutti i permessi</label>
            </div>
            <div v-for="g in SCOPE_GROUPS" :key="g.key" class="mb-2">
              <div class="form-check">
                <input :id="`group-${g.key}`" type="checkbox" class="form-check-input"
                  :checked="groupState(g) === 'all'"
                  :indeterminate="groupState(g) === 'some'"
                  @change="toggleGroup(g)" />
                <label :for="`group-${g.key}`" class="form-check-label fw-semibold">{{ g.label }}</label>
              </div>
              <div class="ms-4">
                <div v-for="s in g.scopes" :key="s" class="form-check form-check-inline">
                  <input :id="`scope-${s.replace(':', '-')}`" v-model="selectedScopes" :value="s" type="checkbox" class="form-check-input" />
                  <label :for="`scope-${s.replace(':', '-')}`" class="form-check-label"><code>{{ s }}</code></label>
                </div>
              </div>
            </div>
          </div>
        <button id="token-create" class="btn btn-primary" @click="create">Crea token</button>
        <div v-if="createdToken" class="alert alert-warning mt-2 mb-0">
          <strong>Copia subito il token, non verrà mostrato di nuovo:</strong>
          <div class="d-flex align-items-center gap-2 mt-1">
            <code class="user-select-all">{{ createdToken }}</code>
            <button id="copy-token" class="btn btn-sm btn-outline-secondary" title="Copia negli appunti" @click="copyToken">
              {{ copied ? '✓' : '📋' }}
            </button>
            <button id="close-token" class="btn btn-sm btn-outline-danger" title="Chiudi" @click="createdToken = null">✕</button>
          </div>
        </div>
      </div>
    </div>

    <div class="table-responsive">
      <table class="table table-striped table-hover">
        <thead><tr><th>Nome</th><th>Permessi</th><th>Ultimo uso</th><th>Scadenza</th><th>Stato</th><th></th></tr></thead>
        <tbody>
          <tr v-for="t in tokens" :key="t.id">
            <td>{{ t.name }}</td>
            <td><span v-for="s in t.scopes" :key="s" class="badge bg-secondary me-1">{{ s }}</span></td>
            <td>{{ t.last_used_at ?? '—' }}</td>
            <td>{{ formatExpiry(t) }}</td>
            <td>
              <span v-if="t.revoked_at" class="badge bg-danger">revocato</span>
              <span v-else-if="isExpired(t)" class="badge bg-warning text-dark">scaduto</span>
              <span v-else class="badge bg-success">attivo</span>
            </td>
            <td><button v-if="!t.revoked_at" class="btn btn-sm btn-danger" @click="revoke(t.id)">Revoca</button></td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
