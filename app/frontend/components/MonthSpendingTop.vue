<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { operationService } from '../services/operationService'
import { monthSpendingTop, type MonthSpendingTop } from '../utils/monthSpendingTop'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'

const now = new Date()
const year = now.getFullYear()
const month = now.getMonth() + 1
const refDate = now.toISOString().slice(0, 10)

const loading = ref(true)
const failed = ref(false)
const result = ref<MonthSpendingTop | null>(null)

const monthLabel = computed(() => `${MONTHS[month - 1].name} ${year}`)

onMounted(async () => {
  try {
    const yearOps = await operationService.year(year)
    const monthOps = yearOps.filter((o) => o.month === month)
    result.value = monthSpendingTop(monthOps, yearOps, refDate)
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
})
</script>

<template>
  <div class="card border-primary mb-3">
    <div class="card-header bg-primary text-white">
      <h3 class="card-title mb-0">Spese di {{ monthLabel }} — top per categoria</h3>
    </div>
    <div class="card-body">
      <div v-if="loading" class="text-muted">Caricamento…</div>
      <div v-else-if="failed" class="alert alert-danger mb-0">
        Impossibile caricare le operazioni del mese corrente. Ricarica la pagina.
      </div>
      <div v-else-if="result && !result.topAbsolute.length" class="text-muted mb-0">
        Nessuna spesa registrata a {{ monthLabel }}.
      </div>
      <div v-else-if="result" class="row">
        <div class="col-md-4">
          <h4>Top 5 per importo</h4>
          <ul class="list-group">
            <li v-for="e in result.topAbsolute" :key="e.typeId" class="list-group-item">
              <div class="d-flex justify-content-between">
                <span>{{ e.typeName }}</span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small v-if="e.roof !== null" class="text-muted d-block"> tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (EUR)</h4>
          <ul v-if="result.topOverAmount.length" class="list-group">
            <li
              v-for="e in result.topOverAmount"
              :key="e.typeId"
              class="list-group-item list-group-item-danger"
            >
              <div class="d-flex justify-content-between">
                <span>{{ e.typeName }}</span>
                <strong>+{{ currency(e.overAmount) }}/mese</strong>
              </div>
              <small class="text-muted d-block"> tetto {{ currency(e.roof) }} · mese {{ currency(e.total) }} · media annua {{ currency(e.yearAvg) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (%)</h4>
          <ul v-if="result.topOverPct.length" class="list-group">
            <li
              v-for="e in result.topOverPct"
              :key="e.typeId"
              class="list-group-item list-group-item-danger"
            >
              <div class="d-flex justify-content-between">
                <span>{{ e.typeName }}</span>
                <strong>+{{ e.overPct!.toFixed(0) }}%</strong>
              </div>
              <small class="text-muted d-block"> tetto {{ currency(e.roof) }} · mese {{ currency(e.total) }} · media annua {{ currency(e.yearAvg) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto.</p>
        </div>
      </div>
    </div>
  </div>
</template>
