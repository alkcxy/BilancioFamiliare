<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { operationService } from '../services/operationService'
import { frequentOperations, frequentOperationQuery, FREQUENT_LIMIT } from '../utils/frequentOperations'
import type { FrequentOperation } from '../utils/frequentOperations'
import { currency } from '../utils/format'

const year = new Date().getFullYear()
const loading = ref(true)
const failed = ref(false)
const shortcuts = ref<FrequentOperation[]>([])

const items = computed(() =>
  shortcuts.value.map((s) => ({ ...s, to: frequentOperationQuery(s) })),
)

onMounted(async () => {
  try {
    const ops = await operationService.year(year)
    shortcuts.value = frequentOperations(ops, FREQUENT_LIMIT)
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
})
</script>

<template>
  <div class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Operazioni frequenti {{ year }} — scorciatoie</h3>
    </div>
    <div class="card-body">
      <div v-if="loading" class="text-muted">Caricamento…</div>
      <div v-else-if="failed" class="alert alert-danger mb-0">
        Impossibile caricare le operazioni frequenti. Ricarica la pagina.
      </div>
      <div v-else-if="!items.length" class="text-muted mb-0">
        Nessuna operazione registrata a {{ year }}.
      </div>
      <div v-else class="d-flex flex-wrap gap-2">
        <router-link
          v-for="item in items"
          :key="item.key"
          :to="item.to"
          class="btn btn-outline-primary btn-sm"
          :title="`Nuova operazione: ${item.typeName} ${item.sign === '-' ? '−' : '+'}${currency(item.amount)}${item.note ? ` — ${item.note}` : ''}`"
        >
          {{ item.typeName }} · {{ item.sign === '-' ? '−' : '+' }}{{ currency(item.amount) }}
          <span class="badge text-bg-secondary ms-1">{{ item.count }}×</span>
        </router-link>
      </div>
    </div>
  </div>
</template>
