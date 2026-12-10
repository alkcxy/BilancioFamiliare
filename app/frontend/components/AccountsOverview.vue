<script setup lang="ts">
import { computed } from 'vue'
import DoughnutChart from './charts/DoughnutChart.vue'
import { currency } from '../utils/format'
import type { AccountSummary } from '../types'

const props = defineProps<{ summary: AccountSummary }>()

const PALETTE = [
  '#0d6efd', '#198754', '#ffc107', '#dc3545', '#6f42c1',
  '#0dcaf0', '#fd7e14', '#20c997', '#6c757d', '#d63384',
]

const pieData = computed(() => {
  const rows = props.summary.accounts.filter((a) => a.balance !== 0)
  return {
    labels: rows.map((a) => a.name),
    datasets: [
      {
        label: 'Saldo',
        data: rows.map((a) => a.balance),
        backgroundColor: rows.map((_, i) => PALETTE[i % PALETTE.length]),
      },
    ],
  }
})

function kindLabel(kind: string): string {
  if (kind === 'cash') return '💵 Contanti'
  if (kind === 'investment') return '📈 Investimento'
  return '🏦 Banca'
}
</script>

<template>
  <div class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Conti e saldi</h3>
    </div>
    <div class="card-body">
      <div class="row g-2 mb-3">
        <div v-for="a in summary.accounts" :key="a.id" class="col-6 col-md-4 col-lg-3">
          <div class="border rounded p-2 h-100">
            <div class="d-flex justify-content-between align-items-center">
              <strong>{{ a.name }}</strong>
              <span class="badge bg-secondary">{{ kindLabel(a.kind) }}</span>
            </div>
            <div class="fs-5">{{ currency(a.balance) }}</div>
          </div>
        </div>
        <div class="col-6 col-md-4 col-lg-3">
          <div class="border rounded p-2 h-100 bg-light">
            <div><strong>Totale</strong></div>
            <div class="fs-5">{{ currency(summary.total_balance) }}</div>
          </div>
        </div>
        <div class="col-6 col-md-4 col-lg-3">
          <div class="border rounded p-2 h-100 bg-light">
            <div><strong>Contante</strong></div>
            <div class="fs-5">{{ currency(summary.cash_balance) }}</div>
          </div>
        </div>
      </div>
      <div v-if="pieData.labels.length" class="accounts-pie">
        <DoughnutChart :data="pieData" />
      </div>
      <p v-else class="text-muted mb-0">Nessun saldo da mostrare nel grafico.</p>
    </div>
  </div>
</template>

<style scoped>
.accounts-pie {
  max-width: 32rem;
  margin: 0 auto;
}
</style>
