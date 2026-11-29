<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { operationService } from '../services/operationService'
import {
  monthSpendingTop,
  yearSpendingTop,
  yearAllCategories,
  yearOpsForType,
  type MonthSpendingEntry,
  type SpendingTop,
} from '../utils/monthSpendingTop'
import type { Operation } from '../types'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'

const now = new Date()
const year = now.getFullYear()
const month = now.getMonth() + 1
const refDate = now.toISOString().slice(0, 10)

const loading = ref(true)
const failed = ref(false)
const result = ref<SpendingTop | null>(null)
const yearTop = ref<SpendingTop | null>(null)
const yearAll = ref<MonthSpendingEntry[]>([])
const yearOps = ref<Operation[]>([])
const modalEntry = ref<{ typeId: number; typeName: string } | null>(null)

const monthLabel = computed(() => `${MONTHS[month - 1].name} ${year}`)
const monthTopAbsolute = computed(() => result.value?.topAbsolute.slice(0, 5) ?? [])
const modalOps = computed(() => (modalEntry.value ? yearOpsForType(yearOps.value, modalEntry.value.typeId) : []))

function openModal(e: { typeId: number; typeName: string }) {
  modalEntry.value = e
}

function closeModal() {
  modalEntry.value = null
}

onMounted(async () => {
  try {
    const ops = await operationService.year(year)
    yearOps.value = ops
    result.value = monthSpendingTop(ops.filter((o) => o.month === month), ops, refDate, 1000)
    yearTop.value = yearSpendingTop(ops, refDate)
    yearAll.value = yearAllCategories(ops, refDate)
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
          <h4>Top 5 per importo (mese)</h4>
          <ul class="list-group">
            <li v-for="e in monthTopAbsolute" :key="e.typeId" class="list-group-item">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                  <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
                </span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small v-if="e.roof !== null" class="text-muted d-block"> tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (EUR, mese)</h4>
          <ul v-if="result.topOverAmount.length" class="list-group">
            <li v-for="e in result.topOverAmount.slice(0, 5)" :key="e.typeId" class="list-group-item list-group-item-danger">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                  <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
                </span>
                <strong>+{{ currency(e.overAmount) }}/mese</strong>
              </div>
              <small class="text-muted d-block"> mese {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto a {{ monthLabel }}.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (%, mese)</h4>
          <ul v-if="result.topOverPct.length" class="list-group">
            <li v-for="e in result.topOverPct.slice(0, 5)" :key="e.typeId" class="list-group-item list-group-item-danger">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                  <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
                </span>
                <strong>+{{ e.overPct!.toFixed(0) }}%</strong>
              </div>
              <small class="text-muted d-block"> mese {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto a {{ monthLabel }}.</p>
        </div>
      </div>
    </div>
  </div>

  <div v-if="yearTop" class="card border-danger mb-3">
    <div class="card-header bg-danger text-white">
      <h3 class="card-title mb-0">Anno {{ year }} — top per categoria</h3>
    </div>
    <div class="card-body">
      <div class="row">
        <div class="col-md-4">
          <h4>Top 5 per importo (anno)</h4>
          <ul class="list-group">
            <li v-for="e in yearTop.topAbsolute" :key="e.typeId" class="list-group-item">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                  <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
                </span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small v-if="e.roof !== null" class="text-muted d-block"> tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento anno (EUR)</h4>
          <ul v-if="yearTop.topOverAmount.length" class="list-group">
            <li v-for="e in yearTop.topOverAmount" :key="e.typeId" class="list-group-item list-group-item-danger">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                  <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
                </span>
                <strong>+{{ currency(e.overAmount) }}</strong>
              </div>
              <small class="text-muted d-block"> tot anno {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese × 12 = {{ currency(e.roof! * 12) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto annuo.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento anno (%)</h4>
          <ul v-if="yearTop.topOverPct.length" class="list-group">
            <li v-for="e in yearTop.topOverPct" :key="e.typeId" class="list-group-item list-group-item-danger">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                  <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
                </span>
                <strong>+{{ e.overPct!.toFixed(0) }}%</strong>
              </div>
              <small class="text-muted d-block"> tot anno {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese × 12 = {{ currency(e.roof! * 12) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto annuo.</p>
        </div>
      </div>
    </div>
  </div>

  <div v-if="yearAll.length" class="card border-secondary mb-3">
    <div class="card-header bg-secondary text-white">
      <h3 class="card-title mb-0">Anno {{ year }} — tutte le categorie per spesa</h3>
    </div>
    <div class="card-body">
      <ul class="list-group">
        <li
          v-for="e in yearAll"
          :key="e.typeId"
          class="list-group-item"
          :class="{ 'list-group-item-danger': e.overAmount !== null }"
        >
          <div class="d-flex justify-content-between">
            <span>
              <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
              <router-link :to="`/types/${e.typeId}/edit`" class="btn btn-outline-secondary btn-sm ms-1 py-0" title="Modifica categoria">✏</router-link>
            </span>
            <strong>{{ currency(e.total) }}</strong>
          </div>
          <small class="text-muted d-block">
            <template v-if="e.roof !== null"> tetto {{ currency(e.roof) }}/mese<span v-if="e.overAmount !== null"> · <strong class="text-danger">+{{ currency(e.overAmount) }} anno</strong></span></template>
            <template v-else>senza tetto</template>
          </small>
        </li>
      </ul>
    </div>
  </div>

  <div
    v-if="modalEntry"
    class="position-fixed top-0 start-0 w-100 h-100 d-flex align-items-center justify-content-center"
    style="background: rgba(0,0,0,0.5); z-index: 1050"
    @click.self="closeModal"
  >
    <div class="card shadow" style="width: min(720px, 92vw); max-height: 85vh; display: flex; flex-direction: column">
      <div class="card-header d-flex justify-content-between align-items-center">
        <strong>{{ modalEntry.typeName }} — operazioni {{ year }} ({{ modalOps.length }})</strong>
        <button type="button" class="btn-close" aria-label="Chiudi" @click="closeModal"></button>
      </div>
      <div class="card-body overflow-auto p-0">
        <ul class="list-group list-group-flush">
          <li v-for="op in modalOps" :key="op.id" class="list-group-item d-flex justify-content-between">
            <span>
              <router-link :to="`/operations/${op.id}/edit`" target="_blank">{{ op.date }}</router-link>
              <small v-if="op.note" class="text-muted"> — {{ op.note }}</small>
            </span>
            <span>{{ currency(op.amount) }}</span>
          </li>
        </ul>
        <p v-if="!modalOps.length" class="text-muted p-3 mb-0">Nessuna operazione a {{ year }}.</p>
      </div>
    </div>
  </div>
</template>
