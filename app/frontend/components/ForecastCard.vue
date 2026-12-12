<script setup lang="ts">
import { computed } from 'vue'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'
import type { Forecast } from '../types'

const props = defineProps<{ forecast: Forecast }>()

const monthLabel = (m: { year: number; month: number }) => `${MONTHS[m.month - 1].abbr} ${m.year}`

const balanceClass = (balance: number) => (balance < 0 ? 'text-danger' : 'text-success')

const summaryClass = computed(() => (props.forecast.over ? 'text-danger' : 'text-success'))
</script>

<template>
  <div class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Previsione prossimi 12 mesi</h3>
    </div>
    <div class="card-body">
      <p class="mb-1">
        Entrata media (12 mesi): <strong>{{ currency(forecast.avg_monthly_income_12m) }}</strong> —
        spesa media prevista: <strong>{{ currency(forecast.avg_monthly_forecast) }}</strong>
      </p>
      <p class="mb-3" :class="summaryClass">
        {{ forecast.over ? 'Disavanzo' : 'Avanzo' }} previsto su 12 mesi:
        <strong>{{ currency(forecast.balance_12m) }}</strong>
      </p>
      <div class="table-responsive">
        <table class="table table-sm mb-0">
          <thead>
            <tr>
              <th>Mese</th>
              <th class="d-none d-sm-table-cell">Ricorrenze</th>
              <th class="d-none d-sm-table-cell">Media storica</th>
              <th>Totale previsto</th>
              <th class="d-none d-sm-table-cell">Entrata rif.</th>
              <th>Saldo</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="m in forecast.months" :key="`${m.year}-${m.month}`">
              <td>{{ monthLabel(m) }}</td>
              <td class="d-none d-sm-table-cell">{{ currency(m.recurrences) }}</td>
              <td class="d-none d-sm-table-cell">{{ currency(m.averages) }}</td>
              <td>{{ currency(m.total) }}</td>
              <td class="d-none d-sm-table-cell">{{ currency(m.income_ref) }}</td>
              <td :class="balanceClass(m.balance)">{{ currency(m.balance) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>
