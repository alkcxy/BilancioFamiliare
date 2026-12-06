<script setup lang="ts">
import { ref, computed, watch, onUnmounted } from 'vue'
import { operationService } from '../services/operationService'
import type { MonthSpendingEntry, Operation, SpendingTop } from '../types'
import { MONTHS } from '../utils/months'
import { currency, formatDate, formatYearMonth } from '../utils/format'

// Presentational: all aggregates come from GET /operations/period_summary/:year/:month.json.
// Only the raw year operations for the detail modal are fetched on demand.
const props = withDefaults(
  defineProps<{
    monthTop?: SpendingTop | null
    yearTop?: SpendingTop | null
    yearWithRoof?: MonthSpendingEntry[]
    yearNoRoof?: MonthSpendingEntry[]
    year: number
    month?: number
  }>(),
  { monthTop: null, yearTop: null, yearWithRoof: () => [], yearNoRoof: () => [] },
)

const month = computed(() => props.month ?? new Date().getMonth() + 1)
const monthLabel = computed(() => `${MONTHS[month.value - 1].name} ${props.year}`)
const showMonthCard = computed(() => !!props.monthTop)
const showYearCards = computed(() => !!props.yearTop)
const monthTopAbsolute = computed(() => props.monthTop?.top_absolute.slice(0, 5) ?? [])

const yearOps = ref<Operation[]>([])
const modalEntry = ref<{ type_id: number; type_name: string } | null>(null)
const modalOps = computed(() =>
  modalEntry.value
    ? yearOps.value
        .filter((o) => o.type_id === modalEntry.value!.type_id)
        .sort((a, b) => b.date.localeCompare(a.date) || b.id - a.id)
    : [],
)

async function openModal(e: MonthSpendingEntry) {
  modalEntry.value = { type_id: e.type_id, type_name: e.type_name }
  yearOps.value = await operationService.year(props.year)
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
</script>

<template>
  <div v-if="showMonthCard && monthTop" class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Spese di {{ monthLabel }} — top per categoria</h3>
    </div>
    <div class="card-body">
      <div v-if="!monthTop.top_absolute.length" class="text-muted mb-0">
        Nessuna spesa registrata a {{ monthLabel }}.
      </div>
      <div v-else class="row">
        <div class="col-md-4">
          <h4>Top 5 per importo (mese)</h4>
          <ul class="list-group">
            <li v-for="e in monthTopAbsolute" :key="e.type_id" class="list-group-item">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.type_name }}</button>
                </span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small class="text-muted d-block">{{ e.roof !== null ? `tetto ${currency(e.roof)}/mese` : "senza tetto" }}</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (EUR, mese)</h4>
          <ul v-if="monthTop.top_over_amount.length" class="list-group">
            <li v-for="e in monthTop.top_over_amount.slice(0, 5)" :key="e.type_id" class="list-group-item" :class="{ 'list-group-item-danger': e.over_amount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.type_name }}</button>
                </span>
                <strong v-if="e.over_amount !== null">+{{ currency(e.over_amount) }}/mese</strong>
                <span v-else class="text-warning">manca {{ currency(e.base! - e.total) }} al tetto</span>
              </div>
              <small class="text-muted d-block"> mese {{ currency(e.total) }} · tetto {{ currency(e.roof) }}/mese</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto a {{ monthLabel }}.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento (%, mese)</h4>
          <ul v-if="monthTop.top_over_pct.length" class="list-group">
            <li v-for="e in monthTop.top_over_pct.slice(0, 5)" :key="e.type_id" class="list-group-item" :class="{ 'list-group-item-danger': e.over_amount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.type_name }}</button>
                </span>
                <strong v-if="e.over_pct !== null">+{{ e.over_pct.toFixed(0) }}%</strong>
                <span v-else-if="e.base === 0" class="text-warning">tetto 0{{ e.roof_from ? ` dal ${formatYearMonth(e.roof_from)}` : '' }}</span>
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
            <li v-for="e in yearTop.top_absolute" :key="e.type_id" class="list-group-item">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.type_name }}</button>
                </span>
                <strong>{{ currency(e.total) }}</strong>
              </div>
              <small class="text-muted d-block">{{ e.roof !== null ? `tetto ${currency(e.roof)}/mese` : "senza tetto" }}</small>
            </li>
          </ul>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento anno (EUR)</h4>
          <ul v-if="yearTop.top_over_amount.length" class="list-group">
            <li v-for="e in yearTop.top_over_amount" :key="e.type_id" class="list-group-item" :class="{ 'list-group-item-danger': e.over_amount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.type_name }}</button>
                </span>
                <strong v-if="e.over_amount !== null">+{{ currency(e.over_amount) }}</strong>
                <span v-else class="text-warning">manca {{ currency(e.base! - e.total) }} al tetto annuo</span>
              </div>
              <small class="text-muted d-block"> tot anno {{ currency(e.total) }} · tetto annuo {{ currency(e.base) }}</small>
            </li>
          </ul>
          <p v-else class="text-muted">Nessuna categoria oltre il tetto annuo.</p>
        </div>
        <div class="col-md-4">
          <h4>Top 5 per sforamento anno (%)</h4>
          <ul v-if="yearTop.top_over_pct.length" class="list-group">
            <li v-for="e in yearTop.top_over_pct" :key="e.type_id" class="list-group-item" :class="{ 'list-group-item-danger': e.over_amount !== null }">
              <div class="d-flex justify-content-between">
                <span>
                  <button type="button" class="btn btn-link btn-sm p-0 text-start" @click="openModal(e)">{{ e.type_name }}</button>
                </span>
                <strong v-if="e.over_pct !== null">+{{ e.over_pct.toFixed(0) }}%</strong>
                <span v-else-if="e.base === 0" class="text-warning">tetto 0{{ e.roof_from ? ` dal ${formatYearMonth(e.roof_from)}` : '' }}</span>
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
      <p v-if="!yearWithRoof.length" class="text-muted mb-0">Nessuna categoria con tetto ha spese a {{ year }}.</p>
          <ul v-else class="list-group">
            <li v-for="e in yearWithRoof" :key="e.type_id" class="list-group-item">
              <div class="d-flex justify-content-between align-items-center gap-2">
                <span class="text-break">{{ e.type_name }}</span>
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
      <p v-if="!yearNoRoof.length" class="text-muted mb-0">Tutte le categorie con spese hanno un tetto.</p>
      <ul v-else class="list-group">
        <li v-for="e in yearNoRoof" :key="e.type_id" class="list-group-item">
          <div class="d-flex justify-content-between align-items-center gap-2">
            <span class="text-break">{{ e.type_name }}</span>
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
                :to="`/types/${e.type_id}/edit`"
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
    :aria-label="`Operazioni ${modalEntry.type_name}`"
    @click.self="closeModal"
  >
    <div class="card shadow" style="width: min(720px, 92vw); max-height: 85vh; display: flex; flex-direction: column">
      <div class="card-header d-flex justify-content-between align-items-center gap-2">
        <strong class="text-break">{{ modalEntry.type_name }} — operazioni {{ year }} ({{ modalOps.length }})</strong>
        <span class="d-flex align-items-center gap-2 flex-shrink-0">
          <router-link
            :to="`/types/${modalEntry.type_id}/edit`"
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
