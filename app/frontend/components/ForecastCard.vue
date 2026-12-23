<script setup lang="ts">
import { computed, ref } from 'vue'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'
import type { Forecast, ForecastMonth } from '../types'

const props = defineProps<{ forecast: Forecast }>()

// two side-by-side tables of 6 months on wide screens, stacked on mobile
const monthHalves = computed(() => [props.forecast.months.slice(0, 6), props.forecast.months.slice(6)])

const expandedMonth = ref<number | null>(null)

const monthLabel = (m: { year: number; month: number }) => `${MONTHS[m.month - 1].abbr} ${m.year}`

const toggleMonth = (k: number) => {
  expandedMonth.value = expandedMonth.value === k ? null : k
}

const balanceClass = (balance: number) => (balance < 0 ? 'text-danger' : 'text-success')

const summaryClass = computed(() => (props.forecast.over ? 'text-danger' : 'text-success'))

const globalIndex = (half: number, i: number) => half * 6 + i

// uncategorized adjustments and investment transfers count as extra entries
const extraSpending = (m: ForecastMonth) => m.extra?.spending ?? []
const extraIncome = (m: ForecastMonth) => m.extra?.income ?? []
</script>

<template>
  <div class="card mb-3">
    <div class="card-header">
      <h3 class="card-title mb-0 fs-6">Previsione prossimi 12 mesi</h3>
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
        Gli aggiustamenti di cassa e i trasferimenti verso o da conti di investimento senza
        categoria contano come voci a parte. Saldo = entrate − uscite del mese.
        Clicca su un mese per il dettaglio per categoria.
      </p>
      <div class="row">
        <div v-for="(half, hi) in monthHalves" :key="hi" class="col-lg-6">
          <div class="table-responsive">
            <table class="table table-sm forecast-table mb-3 mb-lg-0">
              <thead>
                <tr>
                  <th>Mese</th>
                  <th>Entrate</th>
                  <th>Ricorrenze</th>
                  <th>Media 12m</th>
                  <th>Totale</th>
                  <th>Saldo</th>
                </tr>
              </thead>
              <tbody>
                <template v-for="(m, i) in half" :key="`${m.year}-${m.month}`">
                  <tr class="month-row" @click="toggleMonth(globalIndex(hi, i))">
                    <td>
                      <button
                        type="button"
                        class="btn btn-link btn-sm p-0 align-baseline me-1"
                        :aria-expanded="expandedMonth === globalIndex(hi, i)"
                        :aria-label="`Dettaglio per categoria di ${monthLabel(m)}`"
                        :title="`Dettaglio per categoria di ${monthLabel(m)}`"
                        @click.stop="toggleMonth(globalIndex(hi, i))"
                      >{{ expandedMonth === globalIndex(hi, i) ? '▾' : '▸' }}</button>
                      {{ monthLabel(m) }}
                    </td>
                    <td>{{ currency(m.income) }}</td>
                    <td>{{ currency(m.recurrences) }}</td>
                    <td>{{ currency(m.averages) }}</td>
                    <td>{{ currency(m.total) }}</td>
                    <td :class="balanceClass(m.balance)">{{ currency(m.balance) }}</td>
                  </tr>
                  <tr v-if="expandedMonth === globalIndex(hi, i)" class="detail-row">
                    <td colspan="6">
                      <p v-if="!m.by_type.length && !extraSpending(m).length" class="text-muted small mb-1">Nessuna uscita prevista per questo mese.</p>
                      <table v-else class="table table-sm mb-1">
                        <thead>
                          <tr>
                            <th>Categoria</th>
                            <th>Ricorrenze</th>
                            <th>Media 12 mesi</th>
                            <th>Totale</th>
                          </tr>
                        </thead>
                        <tbody>
                          <tr v-for="t in m.by_type" :key="t.type_id">
                            <td>{{ t.name }}</td>
                            <td>{{ currency(t.recurrence) }}</td>
                            <td>{{ currency(t.average) }}</td>
                            <td>{{ currency(t.amount) }}</td>
                          </tr>
                          <tr v-for="t in extraSpending(m)" :key="t.key">
                            <td>{{ t.name }}</td>
                            <td>{{ currency(t.recurrence) }}</td>
                            <td>{{ currency(t.average) }}</td>
                            <td>{{ currency(t.amount) }}</td>
                          </tr>
                        </tbody>
                      </table>
                      <p v-if="extraIncome(m).length" class="small mb-0">
                        Altre entrate:
                        <span v-for="t in extraIncome(m)" :key="t.key" class="me-2">{{ t.name }} {{ currency(t.amount) }}</span>
                      </p>
                    </td>
                  </tr>
                </template>
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.forecast-table :deep(td),
.forecast-table :deep(th) {
  padding: 0.2rem 0.4rem;
}
</style>
