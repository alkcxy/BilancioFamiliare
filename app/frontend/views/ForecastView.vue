<script setup lang="ts">
import { ref, watch, onMounted } from 'vue'
import { useOperationsStore } from '../stores/operations'
import { operationService } from '../services/operationService'
import ForecastCard from '../components/ForecastCard.vue'
import type { Forecast } from '../types'

const store = useOperationsStore()
const forecast = ref<Forecast | null>(null)
const loading = ref(true)
const failed = ref(false)

async function load() {
  failed.value = false
  try {
    forecast.value = await operationService.forecast()
  } catch {
    failed.value = true
  }
}

onMounted(async () => {
  try {
    await load()
  } finally {
    loading.value = false
  }
})

// live updates via ActionCable bump the store version: refresh the forecast
watch(() => store.version, () => {
  load()
})
</script>

<template>
  <div>
    <div class="page-header">
      <h1>Previsione</h1>
    </div>

    <div v-if="loading" class="text-muted">Caricamento…</div>
    <div v-else-if="failed" class="alert alert-warning">
      Impossibile caricare la previsione. Ricarica la pagina.
    </div>
    <ForecastCard v-else-if="forecast" :forecast="forecast" />
  </div>
</template>
