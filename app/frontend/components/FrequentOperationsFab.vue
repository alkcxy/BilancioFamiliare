<script setup lang="ts">
import { ref, computed } from 'vue'
import { operationService } from '../services/operationService'
import { frequentOperations, frequentOperationQuery, FREQUENT_LIMIT } from '../utils/frequentOperations'
import type { FrequentOperation } from '../utils/frequentOperations'
import { currency } from '../utils/format'

const year = new Date().getFullYear()
const open = ref(false)
const loaded = ref(false)
const loading = ref(false)
const failed = ref(false)
const shortcuts = ref<FrequentOperation[]>([])

const items = computed(() =>
  shortcuts.value.map((s) => ({ ...s, to: frequentOperationQuery(s) })),
)

async function loadOnce() {
  if (loaded.value) return
  loaded.value = true
  loading.value = true
  try {
    const ops = await operationService.year(year)
    shortcuts.value = frequentOperations(ops, FREQUENT_LIMIT)
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
}

function show() {
  open.value = true
  loadOnce()
}

function hide() {
  open.value = false
}
</script>

<template>
  <div
    class="frequent-fab"
    style="position:fixed; bottom:1.5rem; right:1.5rem; z-index:1040;"
    @mouseenter="show"
    @mouseleave="hide"
    @focusin="show"
    @focusout="hide"
  >
    <div
      v-if="open"
      class="card shadow"
      style="position:absolute; bottom:4rem; right:0; width:max-content; max-width:20rem;"
      role="dialog"
      aria-label="Operazioni frequenti"
    >
      <div class="card-header py-1 px-2">
        <small class="fw-semibold">Operazioni frequenti</small>
      </div>
      <div class="card-body p-2">
        <div v-if="loading" class="text-muted small">Caricamento…</div>
        <div v-else-if="failed" class="alert alert-danger small mb-0 py-1">
          Impossibile caricare le operazioni frequenti. Ricarica la pagina.
        </div>
        <div v-else-if="!items.length" class="text-muted small mb-0">
          Nessuna operazione registrata a {{ year }}.
        </div>
        <div v-else class="d-flex flex-column gap-1">
          <router-link
            v-for="item in items"
            :key="item.key"
            :to="item.to"
            class="btn btn-outline-primary btn-sm text-start"
            :title="`Nuova operazione: ${item.typeName} ${item.sign === '-' ? '−' : '+'}${currency(item.amount)}${item.note ? ` — ${item.note}` : ''}`"
          >
            {{ item.typeName }} · {{ item.sign === '-' ? '−' : '+' }}{{ currency(item.amount) }}
            <span class="badge text-bg-secondary ms-1">{{ item.count }}×</span>
          </router-link>
        </div>
      </div>
    </div>

    <router-link
      to="/operations/new"
      class="btn btn-primary rounded-circle shadow"
      style="width:3.5rem; height:3.5rem; font-size:1.75rem; line-height:1; display:flex; align-items:center; justify-content:center;"
      title="Nuova operazione"
    >+</router-link>
  </div>
</template>
