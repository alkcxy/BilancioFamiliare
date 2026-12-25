<script setup lang="ts">
import { computed } from 'vue'
import DateHelper, { defaultHorizon } from '../lib/dateHelper'
import { isoOf, formatDate } from '../utils/format'

const props = defineProps<{
  date: string
  repeat: number
  intervalRepeat: number | null
  typeRepeat: string
  weekRepeat: string
  wdayRepeat: string
  lastDateRepeat: string
  dayOfMonthRepeat: string
  suppressed?: string[]
  realized?: { id: number; date: string }[]
  realizedLink?: (id: number) => string
  realizedLabel?: string
  repeatHint?: string
}>()

const emit = defineEmits<{
  'update:repeat': [v: number]
  'update:intervalRepeat': [v: number | null]
  'update:typeRepeat': [v: string]
  'update:weekRepeat': [v: string]
  'update:wdayRepeat': [v: string]
  'update:lastDateRepeat': [v: string]
  'update:dayOfMonthRepeat': [v: string]
  unsuppress: [date: string]
  suppress: [date: string]
}>()

const typesRepeat = [
  { id: '1', name: 'Giorni' },
  { id: '2', name: 'Settimane' },
  { id: '3', name: 'Mesi' },
]
const weeksRepeat = [
  { id: '1', name: 'Primo' }, { id: '2', name: 'Secondo' },
  { id: '3', name: 'Terzo' }, { id: '4', name: 'Quarto' }, { id: '5', name: 'Ultimo' },
]
const wdaysRepeat = [
  { id: '1', name: 'Lunedì' }, { id: '2', name: 'Martedì' }, { id: '3', name: 'Mercoledì' },
  { id: '4', name: 'Giovedì' }, { id: '5', name: 'Venerdì' }, { id: '6', name: 'Sabato' }, { id: '0', name: 'Domenica' },
]

const PREVIEW_LIMIT = 12

const allDates = computed(() => {
  if (
    !props.repeat ||
    !props.intervalRepeat ||
    !props.typeRepeat ||
    !props.date
  ) return []
  try {
    const helper = new DateHelper(props.date)
    const lastDate = props.lastDateRepeat ? new Date(props.lastDateRepeat) : defaultHorizon(props.date)
    return helper.dateRepeatPreview(
      props.intervalRepeat,
      props.typeRepeat,
      props.weekRepeat ?? '',
      props.wdayRepeat ?? '',
      lastDate,
      props.dayOfMonthRepeat ?? '',
    )
  } catch {
    return []
  }
})

const preview = computed(() => {
  const suppressed = new Set(props.suppressed ?? [])
  const realized = new Set((props.realized ?? []).map((r) => r.date))
  return allDates.value.filter((d) => !suppressed.has(isoOf(d.date_time)) && !realized.has(isoOf(d.date_time)))
})
const previewShown = computed(() => preview.value.slice(0, PREVIEW_LIMIT))
const suppressedDates = computed(() => props.suppressed ?? [])
const realizedList = computed(() => (props.realized ?? []).slice(0, PREVIEW_LIMIT))

function onMonthlyWdayChange(event: Event) {
  const value = (event.target as HTMLSelectElement).value
  emit('update:wdayRepeat', value)
  if (value === '') emit('update:weekRepeat', '')
}

function movementDay(): string {
  const day = new Date(props.date).getDate()
  return Number.isNaN(day) ? '1' : String(day)
}

function onTypeRepeatChange(event: Event) {
  const value = (event.target as HTMLSelectElement).value
  emit('update:typeRepeat', value)
  if (value === '3') {
    emit('update:dayOfMonthRepeat', movementDay())
    emit('update:weekRepeat', '')
    emit('update:wdayRepeat', '')
  }
}
</script>

<template>
  <div>
    <div class="row mb-3">
      <label class="col-sm-2 col-form-label">Ripetizione</label>
      <div class="col-sm-10">
        <div class="form-check">
          <input
            id="rep-repeat"
            type="checkbox"
            class="form-check-input"
            :checked="repeat === 1"
            @change="emit('update:repeat', ($event.target as HTMLInputElement).checked ? 1 : 0)"
          />
          <label for="rep-repeat" class="form-check-label">
            Ripeti periodicamente
          </label>
        </div>
        <small class="text-muted">{{ repeatHint ?? "Se l'operazione si ripete periodicamente spunta il check." }}</small>
      </div>
    </div>

    <template v-if="repeat === 1">
      <div class="row mb-3">
        <label for="rep-interval" class="col-sm-2 col-form-label">Ogni</label>
        <div class="col-sm-10 d-flex gap-2">
          <input
            id="rep-interval"
            type="number" step="1" min="1" class="form-control" style="max-width:100px"
            :value="intervalRepeat ?? ''"
            @input="emit('update:intervalRepeat', Number(($event.target as HTMLInputElement).value) || null)"
          />
          <select
            id="rep-type"
            class="form-control" style="max-width:160px"
            :value="typeRepeat"
            @change="onTypeRepeatChange"
          >
            <option value=""></option>
            <option v-for="t in typesRepeat" :key="t.id" :value="t.id">{{ t.name }}</option>
          </select>
        </div>
      </div>

      <div v-if="typeRepeat === '3'" class="row mb-3">
        <label class="col-sm-2 col-form-label">Modalità</label>
        <div class="col-sm-10">
          <div class="d-flex gap-3 mb-2">
            <div class="form-check">
              <input
                type="radio" class="form-check-input" id="monthModeWeekday"
                :checked="dayOfMonthRepeat === ''"
                @change="emit('update:dayOfMonthRepeat', ''); emit('update:weekRepeat', weekRepeat); emit('update:wdayRepeat', wdayRepeat)"
              />
              <label class="form-check-label" for="monthModeWeekday">Per giorno della settimana</label>
            </div>
            <div class="form-check">
              <input
                type="radio" class="form-check-input" id="monthModeDay"
                :checked="dayOfMonthRepeat !== ''"
                @change="emit('update:dayOfMonthRepeat', movementDay()); emit('update:weekRepeat', ''); emit('update:wdayRepeat', '')"
              />
              <label class="form-check-label" for="monthModeDay">Per giorno del mese</label>
            </div>
          </div>
          <div v-if="dayOfMonthRepeat !== ''" class="d-flex align-items-center gap-2">
            <label for="rep-dom" class="mb-0">Giorno</label>
            <input
              id="rep-dom"
              type="number" min="1" max="31" class="form-control" style="max-width:80px"
              placeholder="es. 15"
              :value="dayOfMonthRepeat"
              @input="emit('update:dayOfMonthRepeat', ($event.target as HTMLInputElement).value)"
            />
            <span>del mese</span>
          </div>
          <div v-else class="d-flex gap-2">
            <select
              id="rep-week-monthly"
              class="form-control" style="max-width:130px"
              :value="weekRepeat"
              :disabled="!wdayRepeat"
              @change="emit('update:weekRepeat', ($event.target as HTMLSelectElement).value)"
            >
              <option value=""></option>
              <option v-for="w in weeksRepeat" :key="w.id" :value="w.id">{{ w.name }}</option>
            </select>
            <select
              id="rep-wday-monthly"
              class="form-control" style="max-width:130px"
              :value="wdayRepeat"
              @change="onMonthlyWdayChange"
            >
              <option value=""></option>
              <option v-for="d in wdaysRepeat" :key="d.id" :value="d.id">{{ d.name }}</option>
            </select>
            <span class="align-self-center">del mese</span>
          </div>
        </div>
      </div>

      <div v-if="typeRepeat === '2'" class="row mb-3">
        <label for="rep-wday-weekly" class="col-sm-2 col-form-label">Il</label>
        <div class="col-sm-10 d-flex gap-2">
          <select
            id="rep-wday-weekly"
            class="form-control" style="max-width:130px"
            :value="wdayRepeat"
            @change="emit('update:wdayRepeat', ($event.target as HTMLSelectElement).value)"
          >
            <option value=""></option>
            <option v-for="d in wdaysRepeat" :key="d.id" :value="d.id">{{ d.name }}</option>
          </select>
        </div>
      </div>

      <div class="row mb-3">
        <label for="rep-last-date" class="col-sm-2 col-form-label">Ultima data ripetizione</label>
        <div class="col-sm-10">
          <input
            id="rep-last-date"
            type="date" class="form-control" style="max-width:200px"
            :value="lastDateRepeat"
            @change="emit('update:lastDateRepeat', ($event.target as HTMLInputElement).value)"
          />
          <small class="text-muted">Ultima data entro cui può iniziare l'ultima ripetizione. Senza data fine la regola non scade e l'anteprima mostra i 12 mesi dalla data del movimento.</small>
        </div>
      </div>

      <div v-if="allDates.length" class="row mb-3">
        <label class="col-sm-2 col-form-label">Anteprima date</label>
        <div class="col-sm-10">
          <div class="border rounded p-2 bg-body-tertiary" style="max-height: 132px; overflow-y: auto">
            <span v-for="(d, i) in previewShown" :key="i" class="badge text-bg-secondary me-1 mb-1 fw-normal">
              {{ formatDate(isoOf(d.date_time)) }}
              <button type="button" class="btn-close btn-close-white ms-1" style="font-size: 0.55rem; vertical-align: baseline" title="Escludi questa data" aria-label="Escludi questa data" @click="emit('suppress', isoOf(d.date_time))"></button>
            </span>
            <span v-if="preview.length > previewShown.length" class="text-muted small">
              + {{ preview.length - previewShown.length }} altre
            </span>
          </div>
          <div v-if="realizedList.length" class="mt-1">
            <small class="text-muted me-1">{{ realizedLabel ?? 'Operazioni già create:' }}</small>
            <span v-for="r in realizedList" :key="r.id" class="badge text-bg-success me-1 fw-normal">
              <router-link :to="realizedLink ? realizedLink(r.id) : `/operations/${r.id}`" class="text-white text-decoration-none">{{ formatDate(r.date) }}</router-link>
            </span>
          </div>
          <div v-if="suppressedDates.length" class="mt-1">
            <small class="text-muted me-1">{{ suppressedDates.length }} {{ suppressedDates.length === 1 ? 'data esclusa' : 'date escluse' }}:</small>
            <span v-for="d in suppressedDates" :key="d" class="badge text-bg-light text-decoration-line-through me-1 fw-normal">
              {{ formatDate(d) }}
              <button type="button" class="btn btn-sm p-0 ms-1" style="color: inherit; font-size: 0.7rem; vertical-align: baseline" title="Ripristina questa data" @click="emit('unsuppress', d)">↺</button>
            </span>
          </div>
        </div>
      </div>
    </template>
  </div>
</template>
