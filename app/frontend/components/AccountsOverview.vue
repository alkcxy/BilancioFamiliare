<script setup lang="ts">
import { currency, formatDate, activityStale, kindLabel } from '../utils/format'
import { ACCOUNT_KINDS } from '../types'
import type { AccountSummary } from '../types'

defineProps<{ summary: AccountSummary }>()
</script>

<template>
  <div class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Conti e saldi</h3>
    </div>
    <div class="card-body">
      <div class="row g-2" data-testid="account-boxes">
        <div v-for="a in summary.accounts" :key="a.id" class="col-6 col-md-4 col-lg-3">
          <div class="border rounded p-2 h-100">
            <div class="d-flex flex-wrap justify-content-between align-items-center">
              <strong>{{ a.name }}</strong>
              <span class="badge bg-secondary">{{ kindLabel(a.kind) }}</span>
            </div>
            <div class="fs-5">{{ currency(a.balance) }}</div>
            <div v-if="a.kind === 'investment'" class="small text-muted">
              Ultimo agg.: {{ a.last_activity_at ? formatDate(a.last_activity_at) : 'mai' }}
              <span
                v-if="activityStale(a.last_activity_at)"
                class="badge text-bg-warning"
                title="L'ultimo movimento sul conto risale a più di 30 giorni fa: aggiorna il valore"
              >da aggiornare</span>
            </div>
          </div>
        </div>
      </div>
      <div class="border-top mt-3 pt-3" data-testid="totals-section">
        <h4 class="fs-6 text-muted mb-2">Totali</h4>
        <div class="row g-2" data-testid="kind-totals">
          <div v-for="kind in ACCOUNT_KINDS" :key="kind" class="col-6 col-md-4 col-lg-3">
            <div class="border rounded p-2 h-100 bg-light">
              <div><strong>{{ kindLabel(kind) }}</strong></div>
              <div class="fs-5">{{ currency(summary.totals_by_kind[kind]) }}</div>
            </div>
          </div>
          <div class="col-6 col-md-4 col-lg-3">
            <div class="border rounded p-2 h-100 bg-light">
              <div><strong>Totale</strong></div>
              <div class="fs-5">{{ currency(summary.total_balance) }}</div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>
