<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { apiTokenService } from '../services/apiTokenService'
import type { ApiToken } from '../types'

const ALL_SCOPES = [
  'operations:create', 'operations:update', 'operations:read',
  'types:create', 'types:update', 'types:read',
  'accounts:create', 'accounts:update', 'accounts:read',
  'transfers:create', 'transfers:update', 'transfers:read',
  'withdrawals:create', 'withdrawals:update', 'withdrawals:read',
  'users:read',
]
const READ_SCOPES = ['operations:read', 'types:read', 'users:read', 'withdrawals:read']

const tokens = ref<ApiToken[]>([])
const name = ref('')
const selectedScopes = ref<string[]>([...READ_SCOPES])
const createdToken = ref<string | null>(null)
const copied = ref(false)
const error = ref('')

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
  try {
    const res = await apiTokenService.post(name.value.trim() || 'token', [...selectedScopes.value])
    createdToken.value = res.token
    tokens.value = [
      { id: res.id, name: res.name, scopes: res.scopes, last_used_at: null, revoked_at: null, created_at: res.created_at },
      ...tokens.value,
    ]
    name.value = ''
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
      (endpoint <code>POST /api/v1/operations</code>, vedi <code>docs/api-operations.md</code>).
      Il token in chiaro viene mostrato una sola volta alla creazione.
    </p>

    <div v-if="error" class="alert alert-danger">{{ error }}</div>

    <div class="card mb-3">
      <div class="card-body">
        <div class="row mb-2">
          <div class="col-sm-4">
            <input id="token-name" v-model="name" class="form-control" placeholder="Nome (es. Mistral)" />
          </div>
          <div class="col-sm-8">
            <div v-for="s in ALL_SCOPES" :key="s" class="form-check form-check-inline">
              <input :id="`scope-${s}`" v-model="selectedScopes" :value="s" type="checkbox" class="form-check-input" />
              <label :for="`scope-${s}`" class="form-check-label"><code>{{ s }}</code></label>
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
        <thead><tr><th>Nome</th><th>Permessi</th><th>Ultimo uso</th><th>Stato</th><th></th></tr></thead>
        <tbody>
          <tr v-for="t in tokens" :key="t.id">
            <td>{{ t.name }}</td>
            <td><span v-for="s in t.scopes" :key="s" class="badge bg-secondary me-1">{{ s }}</span></td>
            <td>{{ t.last_used_at ?? '—' }}</td>
            <td><span v-if="t.revoked_at" class="badge bg-danger">revocato</span><span v-else class="badge bg-success">attivo</span></td>
            <td><button v-if="!t.revoked_at" class="btn btn-sm btn-danger" @click="revoke(t.id)">Revoca</button></td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
