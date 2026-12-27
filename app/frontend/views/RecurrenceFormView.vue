<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import FormRepeater from '../components/FormRepeater.vue'
import { recurrenceService } from '../services/recurrenceService'
import { operationService } from '../services/operationService'
import { transferService } from '../services/transferService'
import { currency } from '../utils/format'
import type { RecurrenceRow } from '../types'

const route = useRoute()
const router = useRouter()

const row = ref<RecurrenceRow | null>(null)
const loading = ref(true)
const failed = ref(false)
const saving = ref(false)
const errors = ref<string[]>([])

const date = ref('')
const repeat = ref(0)
const intervalRepeat = ref<number | null>(null)
const typeRepeat = ref('')
const weekRepeat = ref('')
const wdayRepeat = ref('')
const lastDateRepeat = ref('')
const dayOfMonthRepeat = ref('')
const suppressedDates = ref<string[]>([])
const realizedDates = ref<{ id: number; date: string }[]>([])
const amount = ref<string | number>('')

const basePath = computed(() => (row.value?.kind === 'transfer' ? '/transfers' : '/operations'))
const masterPath = computed(() => (row.value ? `${basePath.value}/${row.value.master.id}` : '#'))
const masterTitle = computed(() => row.value?.master.type?.name || row.value?.master.note || '(senza nota)')
const realizedLabel = computed(() => (row.value?.kind === 'transfer' ? 'Trasferimenti già creati:' : 'Operazioni già create:'))

onMounted(async () => {
  try {
    const rows = await recurrenceService.index()
    const found = rows.find((r) => r.id === Number(route.params.id))
    if (!found) {
      failed.value = true
      return
    }
    row.value = found
    const master = found.kind === 'transfer'
      ? await transferService.get(found.master.id)
      : await operationService.get(found.master.id)
    date.value = `${master.year}-${String(master.month).padStart(2, '0')}-${String(master.day).padStart(2, '0')}`
    repeat.value = master.repeat ?? 0
    intervalRepeat.value = master.interval_repeat ?? null
    typeRepeat.value = master.type_repeat ?? ''
    weekRepeat.value = master.week_repeat ?? ''
    wdayRepeat.value = master.wday_repeat ?? ''
    lastDateRepeat.value = master.last_date_repeat ?? ''
    dayOfMonthRepeat.value = master.day_of_month_repeat ?? ''
    suppressedDates.value = master.suppressed ?? []
    realizedDates.value = master.realized ?? []
    amount.value = found.amount_override?.toString() ?? ''
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
})

// date exclusions go through the facade the master belongs to, like the edit forms
function facade() {
  return row.value?.kind === 'transfer' ? transferService : operationService
}

async function suppressDate(d: string) {
  if (!row.value) return
  errors.value = []
  try {
    const res = await facade().suppress(row.value.master.id, d)
    suppressedDates.value = res.suppressed
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore.')
  }
}

async function unsuppressDate(d: string) {
  if (!row.value) return
  errors.value = []
  try {
    const res = await facade().unsuppress(row.value.master.id, d)
    suppressedDates.value = res.suppressed
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore.')
  }
}

async function save() {
  if (!row.value) return
  saving.value = true
  errors.value = []
  try {
    await recurrenceService.update(row.value.id, {
      repeat: repeat.value,
      interval: intervalRepeat.value,
      type: typeRepeat.value,
      week: weekRepeat.value,
      wday: wdayRepeat.value,
      day_of_month: dayOfMonthRepeat.value,
      last_date: lastDateRepeat.value,
      amount: amount.value,
    })
    router.push('/recurrences')
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore.')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div>
    <div v-if="loading" class="text-muted">Caricamento…</div>
    <div v-else-if="failed" class="alert alert-warning">
      Impossibile caricare la ricorrenza. Ricarica la pagina.
    </div>
    <template v-else-if="row">
      <div class="page-header">
        <h1>Modifica ricorrenza</h1>
      </div>

      <div v-for="(err, i) in errors" :key="i" class="alert alert-danger">{{ err }}</div>

      <p>
        <router-link :to="masterPath">{{ masterTitle }}</router-link>
        <span class="text-muted"> · {{ row.summary }}</span>
      </p>

      <FormRepeater
        :date="date"
        :repeat="repeat"
        :interval-repeat="intervalRepeat"
        :type-repeat="typeRepeat"
        :week-repeat="weekRepeat"
        :wday-repeat="wdayRepeat"
        :last-date-repeat="lastDateRepeat"
        :day-of-month-repeat="dayOfMonthRepeat"
        :suppressed="suppressedDates"
        :realized="realizedDates"
        :realized-link="(id: number) => `${basePath}/${id}`"
        :realized-label="realizedLabel"
        repeat-hint="Togli la spunta e salva per interrompere la ricorrenza."
        @update:repeat="repeat = $event"
        @update:interval-repeat="intervalRepeat = $event"
        @update:type-repeat="typeRepeat = $event"
        @update:week-repeat="weekRepeat = $event"
        @update:wday-repeat="wdayRepeat = $event"
        @update:last-date-repeat="lastDateRepeat = $event"
        @update:day-of-month-repeat="dayOfMonthRepeat = $event"
        @suppress="suppressDate"
        @unsuppress="unsuppressDate"
      />

      <div class="mb-3 mt-3">
        <label for="recurrence-amount" class="form-label">Importo occorrenze future</label>
        <input
          id="recurrence-amount"
          v-model="amount"
          type="number"
          step="0.01"
          min="0"
          class="form-control"
          :placeholder="String(row.master.amount)"
        >
        <div class="form-text">
          Lascia vuoto per usare l'importo del primo movimento ({{ currency(row.master.amount) }}).
          Le occorrenze già create non cambiano.
        </div>
      </div>

      <button class="btn btn-primary save-button" :disabled="saving" @click="save">Salva</button>
      <router-link to="/recurrences" class="btn btn-secondary ms-2">Annulla</router-link>
    </template>
  </div>
</template>
