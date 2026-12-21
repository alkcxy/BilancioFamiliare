<script setup lang="ts">
import { ACCOUNT_KINDS, type AccountSummary } from '../types'
import { currency, kindLabel } from '../utils/format'

// Shared totals boxes: one box per account kind plus the grand total
// (optional), drawn last. Used by AccountsOverview (home) and AccountsList
// (accounts page) so the markup stays in one place.
withDefaults(defineProps<{ summary: AccountSummary; grandTotal?: boolean }>(), { grandTotal: true })
</script>

<template>
  <div class="row g-2" data-testid="kind-totals">
    <div v-for="kind in ACCOUNT_KINDS" :key="kind" class="col-6 col-md-4 col-lg-3">
      <div class="border rounded p-2 h-100 bg-light">
        <div><strong>{{ kindLabel(kind) }}</strong></div>
        <div class="fs-5">{{ currency(summary.totals_by_kind[kind]) }}</div>
      </div>
    </div>
    <div v-if="grandTotal" class="col-6 col-md-4 col-lg-3">
      <div class="border rounded p-2 h-100 bg-light">
        <div><strong>Totale</strong></div>
        <div class="fs-5">{{ currency(summary.total_balance) }}</div>
      </div>
    </div>
  </div>
</template>
