<script setup lang="ts">
import { computed } from 'vue'
import { currency } from '../utils/format'
import type { SavingsSummary } from '../utils/savingsVsLimits'

const props = defineProps<{ title: string; summary: SavingsSummary }>()

const rows = computed(() => (props.summary.altro ? [...props.summary.rows, props.summary.altro] : props.summary.rows))
const absVariance = computed(() => Math.abs(props.summary.variance))
const signedVariance = computed(() => (props.summary.variance >= 0 ? '+' : '−') + currency(absVariance.value))
const pct = (n: number) => n.toLocaleString('it-IT', { maximumFractionDigits: 2 }) + '%'
</script>

<template>
  <div class="card mb-3">
    <div class="card-header d-flex justify-content-between align-items-center">
      <strong>{{ title }}</strong>
      <span :class="summary.over ? 'text-danger fw-bold' : 'text-success'">
        {{ summary.over ? 'Oltre i limiti di' : 'Sotto i limiti di' }} {{ currency(absVariance) }}
      </span>
    </div>
    <div class="card-body">
      <ul v-if="rows.length" class="list-group list-group-flush">
        <li v-for="r in rows" :key="r.type_id" class="list-group-item d-flex justify-content-between">
          <span>
            {{ r.name }} <small class="text-muted">(limite {{ currency(r.limit) }})</small>
          </span>
          <span class="text-success">risparmiato {{ currency(r.saved) }} — {{ pct(r.pct) }}</span>
        </li>
      </ul>
      <p v-else class="text-muted mb-0">Nessuna categoria ha risparmiato sul limite nel periodo.</p>
      <div class="small text-muted mt-2">
        Somma limiti {{ currency(summary.totalLimit) }} · spesa {{ currency(summary.totalSpent) }} ·
        <span :class="summary.over ? 'text-danger fw-bold' : 'text-success fw-bold'">scostamento {{ signedVariance }}</span>
      </div>
    </div>
  </div>
</template>
