<script setup lang="ts">
import { computed, ref } from 'vue'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'
import type { Forecast } from '../types'

const props = defineProps<{ forecast: Forecast }>()

const showDetail = ref(false)

const monthLabel = (m: { year: number; month: number }) => `${MONTHS[m.month - 1].abbr} ${m.year}`

const balanceClass = (balance: number) => (balance < 0 ? 'text-danger' : 'text-success')

const summaryClass = computed(() => (props.forecast.over ? 'text-danger' : 'text-success'))
</script>

<template>
  <div class="card mb-3">
    <div class="card-header d-flex justify-content-between align-items-center">
      <h3 class="card-title mb-0 fs-6">Previsione prossimi 12 mesi</h3>
      <button
        class="btn btn-sm btn-outline-secondary"
        :aria-expanded="showDetail"
        @click="showDetail = !showDetail"
      >
        {{ showDetail ? 'Nascondi dettagli' : 'Dettagli mensili' }}
      </button>
    </div>
    <div class="card-body">
      <p class="mb-1">
        Entrate previste: <strong>{{ currency(forecast.avg_monthly_income_forecast) }}/mese</strong> —
        uscite previste: <strong>{{ currency(forecast.avg_monthly_forecast) }}/mese</strong>
      </p>
      <p class="summary mb-1" :class="summaryClass">
        {{ forecast.over ? 'Disavanzo' : 'Avanzo' }} previsto su 12 mesi:
        <strong>{{ currency(forecast.balance_12m) }}</strong>
      </p>
      <p class="mb-3 small text-muted">
        Come si calcola: per ogni mese, uscite = ricorrenze attive + media per categoria degli
        ultimi 12 mesi; entrate = ricorrenze attive + media storica degli ultimi 12 mesi.
        Saldo = entrate − uscite del mese.
      </p>
      <div class="collapse" :class="{ show: showDetail }">
        <div class="table-responsive">
          <table class="table table-sm mb-0">
            <thead>
              <tr>
                <th>Mese</th>
                <th>Entrate</th>
                <th class="d-none d-sm-table-cell">Ricorrenze</th>
                <th class="d-none d-sm-table-cell">Media storica</th>
                <th>Totale uscite</th>
                <th>Saldo</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="m in forecast.months" :key="`${m.year}-${m.month}`">
                <td>{{ monthLabel(m) }}</td>
                <td>{{ currency(m.income) }}</td>
                <td class="d-none d-sm-table-cell">{{ currency(m.recurrences) }}</td>
                <td class="d-none d-sm-table-cell">{{ currency(m.averages) }}</td>
                <td>{{ currency(m.total) }}</td>
                <td :class="balanceClass(m.balance)">{{ currency(m.balance) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</template>
