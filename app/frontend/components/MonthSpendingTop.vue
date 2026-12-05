<script setup lang="ts">
import { ref, computed, onMounted, onUnmounted, watch } from 'vue'
import { operationService } from '../services/operationService'
import {
  monthSpendingTop,
  yearSpendingTop,
  yearTopBySpendNoRoof,
  yearOpsForType,
  type MonthSpendingEntry,
  type SpendingTop,
} from '../utils/monthSpendingTop'
import type { Operation } from '../types'
import { MONTHS } from '../utils/months'
import { currency, formatDate, formatYearMonth } from '../utils/format'

// without props the component shows the current month/year (home page);
// with year+month it renders only the month card, with year only the year cards
const props = withDefaults(defineProps<{ year?: number; month?: number }>(), {})

const pad2 = (n: number) => String(n).padStart(2, '0')
const now = new Date()
const year = computed(() => props.year ?? now.getFullYear())
const month = computed(() => props.month ?? now.getMonth() + 1)
// for an explicit period the roof is evaluated at the end of that month
const refDate = computed(() => {
  if (props.year !== undefined && props.month !== undefined) {
    const lastDay = new Date(year.value, month.value, 0).getDate()
    return `${year.value}-${pad2(month.value)}-${pad2(lastDay)}`
  }
  return `${year.value}-${pad2(month.value)}-${pad2(now.getDate())}`
})
const singleMonth = computed(() => props.year !== undefined && props.month !== undefined)
const singleYear = computed(() => props.year !== undefined && props.month === undefined)
const showMonthCard = computed(() => !singleYear.value)
const showYearCards = computed(() => !singleMonth.value)

const loading = ref(true)
const failed = ref(false)
const result = ref<SpendingTop | null>(null)
const yearTop = ref<SpendingTop | null>(null)
const yearNoRoofTop = ref<MonthSpendingEntry[]>([])
const yearOps = ref<Operation[]>([])
const modalEntry = ref<{ typeId: number; typeName: string } | null>(null)

const monthLabel = computed(() => `${MONTHS[month.value - 1].name} ${year.value}`)
const monthTopAbsolute = computed(() => result.value?.topAbsolute.slice(0, 5) ?? [])
const yearTopAbsolute = computed(() =>
  yearSpendingTop(yearOps.value, year.value, refDate.value, 1000)
    .topAbsolute.filter((e) => e.roof !== null)
    .slice(0, 5),
)
const modalOps = computed(() => (modalEntry.value ? yearOpsForType(yearOps.value, modalEntry.value.typeId) : []))

function openModal(e: { typeId: number; typeName: string }) {
  modalEntry.value = e
}

function closeModal() {
  modalEntry.value = null
}

function onKeydown(e: KeyboardEvent) {
  if (e.key === 'Escape') closeModal()
}

watch(modalEntry, (v) => {
  if (v) {
    document.addEventListener('keydown', onKeydown)
    document.body.style.overflow = 'hidden'
  } else {
    document.removeEventListener('keydown', onKeydown)
    document.body.style.overflow = ''
  }
})

onUnmounted(() => {
  document.removeEventListener('keydown', onKeydown)
  document.body.style.overflow = ''
})

onMounted(async () => {
  try {
    const ops = await operationService.year(year.value)
    yearOps.value = ops
    result.value = monthSpendingTop(ops.filter((o) => o.month === month.value), ops, refDate.value, 1000)
    yearTop.value = yearSpendingTop(ops, year.value, refDate.value)
    yearNoRoofTop.value = yearTopBySpendNoRoof(ops, year.value, refDate.value, 5)
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
})
</script>

<template>
  <div v-if="showMonthCard" class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Spese di {{ monthLabel }} — top per categoria</h3>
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
                </span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small class="text-muted d-block">{{ e.roof !== null ? `tetto ${currency(e.roof)}/mese` : "senza tetto" }}</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (EUR, mese)</h4>
          <ul v-if="result.topOverAmount.length" class="list-group">
            <li v-for="e in result.topOverAmount.slice(0, 5)" :key="e.typeId" class="list-group-item" :class="{ 'list-group-item-danger': e.overAmount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                </span>
                <strong v-if="e.overAmount !== null">+{{ currency(e.overAmount) }}/mese</strong>
                <span v-else class="text-warning">manca {{ currency(e.base! - e.total) }} al tetto</span>
              </div>
              <small class="text-muted d-block"> mese {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto a {{ monthLabel }}.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (%, mese)</h4>
          <ul v-if="result.topOverPct.length" class="list-group">
            <li v-for="e in result.topOverPct.slice(0, 5)" :key="e.typeId" class="list-group-item" :class="{ 'list-group-item-danger': e.overAmount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                </span>
                <strong v-if="e.overPct !== null">+{{ e.overPct.toFixed(0) }}%</strong>
                <span v-else-if="e.base === 0" class="text-warning">tetto 0{{ e.roofFrom ? ` dal ${formatYearMonth(e.roofFrom)}` : '' }}</span>
                <span v-else class="text-warning">{{ ((e.total / e.base!) * 100).toFixed(0) }}% del tetto</span>
              </div>
              <small class="text-muted d-block"> mese {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto a {{ monthLabel }}.</p>
        </div>
      </div>
    </div>
  </div>

  <div v-if="showYearCards && yearTop" class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Anno {{ year }} — top per categoria</h3>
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
                </span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small class="text-muted d-block">{{ e.roof !== null ? `tetto ${currency(e.roof)}/mese` : "senza tetto" }}</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento anno (EUR)</h4>
          <ul v-if="yearTop.topOverAmount.length" class="list-group">
            <li v-for="e in yearTop.topOverAmount" :key="e.typeId" class="list-group-item" :class="{ 'list-group-item-danger': e.overAmount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                </span>
                <strong v-if="e.overAmount !== null">+{{ currency(e.overAmount) }}</strong>
                <span v-else class="text-warning">manca {{ currency(e.base! - e.total) }} al tetto annuo</span>
              </div>
              <small class="text-muted d-block"> tot anno {{ currency(e.total) }} · tetto annuo {{ currency(e.base) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto annuo.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento anno (%)</h4>
          <ul v-if="yearTop.topOverPct.length" class="list-group">
            <li v-for="e in yearTop.topOverPct" :key="e.typeId" class="list-group-item" :class="{ 'list-group-item-danger': e.overAmount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.typeName }}</button>
                </span>
                <strong v-if="e.overPct !== null">+{{ e.overPct.toFixed(0) }}%</strong>
                <span v-else-if="e.base === 0" class="text-warning">tetto 0{{ e.roofFrom ? ` dal ${formatYearMonth(e.roofFrom)}` : '' }}</span>
                <span v-else class="text-warning">{{ ((e.total / e.base!) * 100).toFixed(0) }}% del tetto annuo</span>
              </div>
              <small class="text-muted d-block"> tot anno {{ currency(e.total) }} · tetto annuo {{ currency(e.base) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto annuo.</p>
        </div>
      </div>
    </div>
  </div>

  <div v-if="showYearCards && yearTop" class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Anno {{ year }} — top 5 categorie</h3>
    </div>
    <div class="card-body">
      <div class="row">
        <div class="col-md-6">
      <h4 class="fs-6">Con tetto</h4>
      <p v-if="!yearTopAbsolute.length" class="text-muted mb-0">Nessuna categoria con tetto ha spese a {{ year }}.</p>
          <ul v-else class="list-group">
            <li v-for="e in yearTopAbsolute" :key="e.typeId" class="list-group-item">
              <div class="d-flex justify-content-between align-items-center gap-2">
                <span class="text-break">{{ e.typeName }}</span>
                <span class="d-flex align-items-center gap-1 flex-shrink-0">
                  <strong>{{ currency(e.total) }}</strong>
                  <button
                    type="button"
                    class="btn btn-outline-primary btn-sm"
                    title="Mostra le operazioni dell'anno per questa categoria"
                    aria-label="Mostra le operazioni dell'anno per questa categoria"
                    @click="openModal(e)"
                  >📋 Operazioni</button>
                </span>
              </div>
              <small class="text-muted d-block">tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
        </div>
        <div class="col-md-6">
      <h4 class="fs-6">Senza tetto</h4>
      <p v-if="!yearNoRoofTop.length" class="text-muted mb-0">Tutte le categorie con spese hanno un tetto.</p>
      <ul v-else class="list-group">
        <li v-for="e in yearNoRoofTop" :key="e.typeId" class="list-group-item">
          <div class="d-flex justify-content-between align-items-center gap-2">
            <span class="text-break">{{ e.typeName }}</span>
            <span class="d-flex align-items-center gap-1 flex-shrink-0">
              <strong>{{ currency(e.total) }}</strong>
              <button
                type="button"
                class="btn btn-outline-primary btn-sm"
                title="Mostra le operazioni dell'anno per questa categoria"
                aria-label="Mostra le operazioni dell'anno per questa categoria"
                @click="openModal(e)"
              >📋 Operazioni</button>
              <router-link
                :to="`/types/${e.typeId}/edit`"
                class="btn btn-outline-secondary btn-sm"
                title="Modifica la categoria e il suo tetto di spesa"
                aria-label="Modifica la categoria e il suo tetto di spesa"
              >✏️ Modifica</router-link>
            </span>
          </div>
          <small class="text-muted d-block">senza tetto</small>
        </li>
      </ul>
        </div>
      </div>
    </div>
  </div>

  <div
    v-if="modalEntry"
    class="position-fixed top-0 start-0 w-100 h-100 d-flex align-items-center justify-content-center"
    style="background: rgba(0,0,0,0.5); z-index: 1050"
    role="dialog"
    aria-modal="true"
    :aria-label="`Operazioni ${modalEntry.typeName}`"
    @click.self="closeModal"
  >
    <div class="card shadow" style="width: min(720px, 92vw); max-height: 85vh; display: flex; flex-direction: column">
      <div class="card-header d-flex justify-content-between align-items-center gap-2">
        <strong class="text-break">{{ modalEntry.typeName }} — operazioni {{ year }} ({{ modalOps.length }})</strong>
        <span class="d-flex align-items-center gap-2 flex-shrink-0">
          <router-link
            :to="`/types/${modalEntry.typeId}/edit`"
            class="btn btn-outline-secondary btn-sm"
            title="Modifica la categoria e il suo tetto di spesa"
            aria-label="Modifica la categoria e il suo tetto di spesa"
          >✏️ Modifica</router-link>
          <button type="button" class="btn-close" aria-label="Chiudi" @click="closeModal"></button>
        </span>
      </div>
      <div class="card-body overflow-auto p-0">
        <ul class="list-group list-group-flush">
          <li v-for="op in modalOps" :key="op.id" class="list-group-item d-flex justify-content-between">
            <span>
              <router-link :to="`/operations/${op.id}/edit`" target="_blank" rel="noopener noreferrer">{{ formatDate(op.date) }}</router-link>
              <small v-if="op.note" class="text-muted"> — {{ op.note }}</small>
            </span>
            <span :class="op.sign === '-' ? 'text-danger' : 'text-success'">
              {{ op.sign === '-' ? '−' : '+' }}{{ currency(op.amount) }}
            </span>
          </li>
        </ul>
        <p v-if="!modalOps.length" class="text-muted p-3 mb-0">Nessuna operazione a {{ year }}.</p>
      </div>
    </div>
  </div>
</template>
