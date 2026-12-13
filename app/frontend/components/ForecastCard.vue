<script setup lang="ts">
import { computed, ref } from 'vue'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'
import type { Forecast } from '../types'

const props = defineProps<{ forecast: Forecast }>()

const showDetail = ref(false)
const expandedMonth = ref<number | null>(null)

const monthLabel = (m: { year: number; month: number }) => `${MONTHS[m.month - 1].abbr} ${m.year}`

const toggleMonth = (k: number) => {
  expandedMonth.value = expandedMonth.value === k ? null : k
}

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
        Saldo = entrate − uscite del mese. Clicca su un mese per il dettaglio per categoria.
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
              <template v-for="(m, k) in forecast.months" :key="`${m.year}-${m.month}`">
                <tr class="month-row" @click="toggleMonth(k)">
                  <td>
                    <button
                      type="button"
                      class="btn btn-link btn-sm p-0 align-baseline me-1"
                      :aria-expanded="expandedMonth === k"
                      :aria-label="`Dettaglio per categoria di ${monthLabel(m)}`"
                      :title="`Dettaglio per categoria di ${monthLabel(m)}`"
                      @click.stop="toggleMonth(k)"
                    >{{ expandedMonth === k ? '▾' : '▸' }}</button>
                    {{ monthLabel(m) }}
                  </td>
                  <td>{{ currency(m.income) }}</td>
                  <td class="d-none d-sm-table-cell">{{ currency(m.recurrences) }}</td>
                  <td class="d-none d-sm-table-cell">{{ currency(m.averages) }}</td>
                  <td>{{ currency(m.total) }}</td>
                  <td :class="balanceClass(m.balance)">{{ currency(m.balance) }}</td>
                </tr>
                <tr v-if="expandedMonth === k" class="detail-row">
                  <td colspan="6">
                    <p v-if="!m.by_type.length" class="text-muted small mb-1">Nessuna uscita prevista per questo mese.</p>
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
                      </tbody>
                    </table>
                  </td>
                </tr>
              </template>
            </tbody>
          </table>
        </div>
      </div>
    </div>
  </div>
</template>
