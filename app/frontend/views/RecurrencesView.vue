<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { recurrenceService } from '../services/recurrenceService'
import { operationService } from '../services/operationService'
import { transferService } from '../services/transferService'
import { currency, formatDate } from '../utils/format'
import RecurrenceDatePreview from '../components/RecurrenceDatePreview.vue'
import type { RecurrenceRow } from '../types'

const rows = ref<RecurrenceRow[]>([])
const loading = ref(true)
const failed = ref(false)
const errors = ref<string[]>([])
const confirmStopId = ref<number | null>(null)
const showInactive = ref(false)

const activeRows = computed(() => rows.value.filter((r) => r.active))
const inactiveRows = computed(() => rows.value.filter((r) => !r.active))

async function load() {
  failed.value = false
  errors.value = []
  try {
    rows.value = await recurrenceService.index()
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
}

onMounted(load)

// date exclusions go through the facade the master belongs to
function facadeFor(row: RecurrenceRow) {
  return row.kind === 'transfer' ? transferService : operationService
}

function basePathFor(row: RecurrenceRow) {
  return row.kind === 'transfer' ? '/transfers' : '/operations'
}

function masterPath(row: RecurrenceRow) {
  return `${basePathFor(row)}/${row.master.id}`
}

function realizedLinkFor(row: RecurrenceRow) {
  return (id: number) => `${basePathFor(row)}/${id}`
}

function realizedLabelFor(row: RecurrenceRow) {
  return row.kind === 'transfer' ? 'Trasferimenti già creati:' : 'Operazioni già create:'
}

async function toggleDate(row: RecurrenceRow, date: string, suppressed: boolean) {
  errors.value = []
  try {
    const facade = facadeFor(row)
    if (suppressed) await facade.unsuppress(row.master.id, date)
    else await facade.suppress(row.master.id, date)
    await load()
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore.')
  }
}

async function stopRule(row: RecurrenceRow) {
  errors.value = []
  try {
    await recurrenceService.deactivate(row.id)
    confirmStopId.value = null
    await load()
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore.')
  }
}
</script>

<template>
  <div>
    <div class="page-header">
      <h1>Ricorrenze</h1>
    </div>

    <div v-if="loading" class="text-muted">Caricamento…</div>
    <div v-else-if="failed" class="alert alert-warning">
      Impossibile caricare le ricorrenze. Ricarica la pagina.
    </div>
    <template v-else>
      <div v-for="(err, i) in errors" :key="i" class="alert alert-danger">{{ err }}</div>

      <div v-if="activeRows.length === 0" class="text-muted">Nessuna ricorrenza attiva.</div>

      <div v-for="row in activeRows" :key="row.id" class="card recurrence-card mb-3" :data-rule-id="row.id">
        <div class="card-body">
          <div class="d-flex justify-content-between align-items-start gap-3">
            <div>
              <h2 class="h5 mb-1">
                <router-link :to="masterPath(row)">{{ row.master.type ? row.master.type.name : (row.master.note || '(senza nota)') }}</router-link>
              </h2>
              <div v-if="row.master.type && row.master.note">{{ row.master.note }}</div>
              <div class="text-muted">{{ row.summary }}</div>
              <div v-if="row.amount_override != null">
                {{ currency(row.effective_amount ?? row.master.amount) }}
                <span class="text-muted">per le prossime occorrenze (primo movimento: {{ currency(row.master.amount) }})</span>
              </div>
              <div v-else>{{ currency(row.master.amount) }}</div>
              <div class="text-muted">
                <span v-if="row.master.from_account">{{ row.master.from_account.name }}</span>
                <span v-if="row.master.from_account && row.master.to_account"> → </span>
                <span v-if="row.master.to_account">{{ row.master.to_account.name }}</span>
              </div>
              <div>
                Prossima occorrenza:
                <span v-if="row.next_occurrence" :data-next-occurrence="row.next_occurrence">{{ formatDate(row.next_occurrence) }}</span>
                <span v-else>nessuna</span>
              </div>
              <div>
                Fine:
                <span v-if="row.end_date" :data-end-date="row.end_date">{{ formatDate(row.end_date) }}</span>
                <span v-else>nessuna scadenza</span>
              </div>
            </div>
            <div class="text-end text-nowrap">
              <router-link :to="`/recurrences/${row.id}/edit`" class="btn btn-sm btn-warning me-1" title="Modifica ricorrenza">✏</router-link>
              <button v-if="confirmStopId !== row.id" class="btn btn-sm btn-danger stop-rule" @click="confirmStopId = row.id">
                Interrompi
              </button>
              <div v-else class="confirm-stop">
                <span class="me-1">Confermi?</span>
                <button class="btn btn-sm btn-danger confirm-yes" @click="stopRule(row)">Sì, interrompi</button>
                <button class="btn btn-sm btn-secondary confirm-no ms-1" @click="confirmStopId = null">Annulla</button>
              </div>
            </div>
          </div>

          <RecurrenceDatePreview
            v-if="row.recurrence"
            :dates="row.recurrence.planned.map((p) => p.date)"
            :realized="row.recurrence.siblings"
            :realized-link="realizedLinkFor(row)"
            :realized-label="realizedLabelFor(row)"
            :suppressed="row.recurrence.suppressed"
            class="mt-3"
            @suppress="(d: string) => toggleDate(row, d, false)"
            @unsuppress="(d: string) => toggleDate(row, d, true)"
          />
        </div>
      </div>

      <div v-if="inactiveRows.length" class="mt-4">
        <button class="btn btn-sm btn-secondary toggle-inactive" @click="showInactive = !showInactive">
          {{ showInactive ? 'Nascondi' : 'Mostra' }} ricorrenze interrotte ({{ inactiveRows.length }})
        </button>
        <div v-if="showInactive" class="inactive-section mt-2">
          <div v-for="row in inactiveRows" :key="row.id" class="card recurrence-card mb-2" :data-rule-id="row.id">
            <div class="card-body py-2">
              <router-link :to="masterPath(row)">{{ row.master.type ? row.master.type.name : (row.master.note || '(senza nota)') }}</router-link>
              <span v-if="row.master.type && row.master.note" class="text-muted"> · {{ row.master.note }}</span>
              <span class="text-muted"> · {{ row.summary }} · interrotta</span>
              <router-link :to="`/recurrences/${row.id}/edit`" class="btn btn-sm btn-warning ms-2" title="Modifica ricorrenza">✏</router-link>
            </div>
          </div>
        </div>
      </div>
    </template>
  </div>
</template>
