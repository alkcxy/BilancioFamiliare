<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { operationService } from '../services/operationService'
import { monthSpendingTop, yearOpsForType, type MonthSpendingTop } from '../utils/monthSpendingTop'
import type { Operation } from '../types'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'

const now = new Date()
const year = now.getFullYear()
const month = now.getMonth() + 1
const refDate = now.toISOString().slice(0, 10)

const loading = ref(true)
const failed = ref(false)
const result = ref<MonthSpendingTop | null>(null)
const yearOps = ref<Operation[]>([])
const expanded = ref<number | null>(null)

const monthLabel = computed(() => `${MONTHS[month - 1].name} ${year}`)

function toggleType(typeId: number) {
  expanded.value = expanded.value === typeId ? null : typeId
}

function opsFor(typeId: number): Operation[] {
  return yearOpsForType(yearOps.value, typeId)
}

onMounted(async () => {
  try {
    const ops = await operationService.year(year)
    yearOps.value = ops
    result.value = monthSpendingTop(ops.filter((o) => o.month === month), ops, refDate)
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
                <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="toggleType(e.typeId)">{{ e.typeName }}</button>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small v-if="e.roof !== null" class="text-muted d-block"> tetto {{ currency(e.roof) }}/mese</small>
              <ul v-if="expanded === e.typeId" class="list-group list-group-flush mt-1">
                <li v-for="op in opsFor(e.typeId)" :key="op.id" class="list-group-item d-flex justify-content-between px-2 py-1">
                  <span>{{ op.date }}<small v-if="op.note" class="text-muted"> — {{ op.note }}</small></span>
                  <span>{{ currency(op.amount) }}</span>
                </li>
              </ul>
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
                <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="toggleType(e.typeId)">{{ e.typeName }}</button>
                <strong>+{{ currency(e.overAmount) }}/mese</strong>
              </div>
              <small class="text-muted d-block"> tetto {{ currency(e.roof) }} · mese {{ currency(e.total) }} · media annua {{ currency(e.yearAvg) }}</small>
              <ul v-if="expanded === e.typeId" class="list-group list-group-flush mt-1">
                <li v-for="op in opsFor(e.typeId)" :key="op.id" class="list-group-item d-flex justify-content-between px-2 py-1">
                  <span>{{ op.date }}<small v-if="op.note" class="text-muted"> — {{ op.note }}</small></span>
                  <span>{{ currency(op.amount) }}</span>
                </li>
              </ul>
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
                <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="toggleType(e.typeId)">{{ e.typeName }}</button>
                <strong>+{{ e.overPct!.toFixed(0) }}%</strong>
              </div>
              <small class="text-muted d-block"> tetto {{ currency(e.roof) }} · mese {{ currency(e.total) }} · media annua {{ currency(e.yearAvg) }}</small>
              <ul v-if="expanded === e.typeId" class="list-group list-group-flush mt-1">
                <li v-for="op in opsFor(e.typeId)" :key="op.id" class="list-group-item d-flex justify-content-between px-2 py-1">
                  <span>{{ op.date }}<small v-if="op.note" class="text-muted"> — {{ op.note }}</small></span>
                  <span>{{ currency(op.amount) }}</span>
                </li>
              </ul>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto.</p>
        </div>
      </div>
    </div>
  </div>
</template>
