<script setup lang="ts">
import { computed } from 'vue'
import { formatDate } from '../utils/format'

// The "Anteprima date" block of the repetition form, shared with the
// recurrences page so both show the same preview: planned date badges with an
// exclude button, created occurrences as links, excluded dates with a restore
// button. dates are ISO strings already net of realized and excluded dates.
const props = withDefaults(defineProps<{
  dates: string[]
  realized?: { id: number; date: string }[]
  realizedLink?: (id: number) => string
  realizedLabel?: string
  suppressed?: string[]
  label?: string
  limit?: number
}>(), {
  label: 'Anteprima date',
  limit: 12,
})

const emit = defineEmits<{
  suppress: [date: string]
  unsuppress: [date: string]
}>()

const previewShown = computed(() => props.dates.slice(0, props.limit))
const realizedList = computed(() => (props.realized ?? []).slice(0, props.limit))
const suppressedDates = computed(() => props.suppressed ?? [])
</script>

<template>
  <div class="row mb-3">
    <label class="col-sm-2 col-form-label">{{ label }}</label>
    <div class="col-sm-10">
      <div class="border rounded p-2 bg-body-tertiary" style="max-height: 132px; overflow-y: auto">
        <span v-for="d in previewShown" :key="d" class="badge text-bg-secondary me-1 mb-1 fw-normal">
          {{ formatDate(d) }}
          <button type="button" class="btn-close btn-close-white ms-1" style="font-size: 0.55rem; vertical-align: baseline" title="Escludi questa data" aria-label="Escludi questa data" @click="emit('suppress', d)"></button>
        </span>
        <span v-if="dates.length > previewShown.length" class="text-muted small">
          + {{ dates.length - previewShown.length }} altre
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
