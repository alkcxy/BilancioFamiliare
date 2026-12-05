<script setup lang="ts">
import { ref, computed, onMounted, watch } from 'vue'
import { useOperationsStore } from '../stores/operations'
import { operationService } from '../services/operationService'
import { typeService } from '../services/typeService'
import { filterByOr } from '../utils/operationsGrouping'
import { buildChartData } from '../utils/chartData'
import { savingsVsLimits } from '../utils/savingsVsLimits'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'
import FilterYears from './FilterYears.vue'
import FilterTypes from './FilterTypes.vue'
import MonthSpendingTop from '../components/MonthSpendingTop.vue'
import SpendingVsIncomeBar from '../components/SpendingVsIncomeBar.vue'
import SavingsVsLimitsCard from '../components/SavingsVsLimitsCard.vue'
import BarChart from '../components/charts/BarChart.vue'
import LineChart from '../components/charts/LineChart.vue'
import type { Type, SpendingVsIncome } from '../types'

const store = useOperationsStore()

const selectedYears = ref<number[]>([])
const selectedTypes = ref<Type[]>([])
const allTypes = ref<Type[]>([])
const failed = ref(false)
const spendingVsIncome = ref<SpendingVsIncome | null>(null)
const summaryFailed = ref(false)

const now = new Date()
const currentYear = now.getFullYear()
const currentMonth = now.getMonth() + 1

const currentYearOps = computed(() => store.byYear.get(currentYear) ?? [])
const currentMonthOps = computed(() => currentYearOps.value.filter((o) => o.month === currentMonth))
// the savings cards need the full types list (master_type_id, disabled), so
// they render only once getList has resolved
const savingsYearCard = computed(() => savingsVsLimits(currentYearOps.value, allTypes.value, currentYear))
const savingsMonthCard = computed(() => savingsVsLimits(currentMonthOps.value, allTypes.value, currentYear, currentMonth))
const savingsYearTitle = `Risparmi sui limiti di spesa ${currentYear}`
const savingsMonthTitle = computed(() => `Risparmi sui limiti di spesa — ${MONTHS[currentMonth - 1].name} ${currentYear}`)

function loadSummary() {
  summaryFailed.value = false
  operationService
    .spendingVsIncome()
    .then((d) => (spendingVsIncome.value = d))
    .catch(() => (summaryFailed.value = true))
}

onMounted(() => {
  loadSummary()
  typeService
    .getList()
    .then((ts) => (allTypes.value = ts))
    .catch(() => (failed.value = true))
  operationService.year(currentYear).catch(() => (failed.value = true))
})
// live updates via ActionCable mutate the store: refresh the summary too
watch(() => store.maxByYear, loadSummary)

const allOps = computed(() => selectedYears.value.flatMap((y) => store.byYear.get(y) ?? []))

const filteredOps = computed(() =>
  selectedTypes.value.length ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)

const chartData = computed(() => buildChartData(filteredOps.value))

function onYearsChanged(years: number[]) {
  selectedYears.value = years
  failed.value = false
  Promise.all(years.map((y) => operationService.year(y))).catch(() => {
    failed.value = true
  })
}
</script>

<template>
  <div>
    <div class="page-header">
      <h1>Grafici generali</h1>
    </div>

    <div v-if="spendingVsIncome?.current_year_by_user?.length" class="row">
      <div v-for="u in spendingVsIncome.current_year_by_user" :key="u.user_id" class="col-md-6">
        <div class="card mb-3">
          <div class="card-header">
            <h3 class="card-title mb-0 fs-6">Entrate {{ spendingVsIncome.current_year.year }} — {{ u.name }}</h3>
          </div>
          <div class="card-body">
            <strong>{{ currency(u.amount) }}</strong>
          </div>
        </div>
      </div>
    </div>

    <div v-if="summaryFailed" class="alert alert-warning mt-3">
      Impossibile caricare il riepilogo spese vs entrate.
    </div>

    <template v-if="spendingVsIncome">
      <SpendingVsIncomeBar
        title="Mese corrente vs entrate medie (12 mesi)"
        :income-ref="spendingVsIncome.avg_monthly_income_12m"
        :total-spending="spendingVsIncome.current_month.total_spending"
        :by-type="spendingVsIncome.current_month.by_type"
        :over="spendingVsIncome.current_month.over"
      />
      <SpendingVsIncomeBar
        :title="`Anno ${spendingVsIncome.current_year.year} vs guadagni anno in corso`"
        :income-ref="spendingVsIncome.current_year.income"
        :total-spending="spendingVsIncome.current_year.total_spending"
        :by-type="spendingVsIncome.current_year.by_type"
        :over="spendingVsIncome.current_year.over"
      />
      <SpendingVsIncomeBar
        :title="`Limiti di spesa ${spendingVsIncome.limits.year} vs stipendio medio (12 mesi)`"
        :income-ref="spendingVsIncome.limits.income_ref"
        :total-spending="spendingVsIncome.limits.total_limit"
        :by-type="spendingVsIncome.limits.by_type"
        :over="spendingVsIncome.limits.over"
      />
    </template>

    <template v-if="allTypes.length">
      <SavingsVsLimitsCard :title="savingsYearTitle" :summary="savingsYearCard" />
      <SavingsVsLimitsCard :title="savingsMonthTitle" :summary="savingsMonthCard" />
    </template>

    <MonthSpendingTop />

    <FilterYears @changed="onYearsChanged" />
    <FilterTypes @changed="selectedTypes = $event" />

    <div v-if="failed" class="alert alert-danger mt-3">
      Impossibile caricare le operazioni. Ricarica la pagina.
    </div>

    <div v-if="!allOps.length" class="alert alert-info mt-3">
      Seleziona uno o più anni per visualizzare i grafici.
    </div>

    <template v-else>
      <div class="card mb-3">
        <div class="card-header">
          <h3 class="card-title mb-0 fs-6">Entrate/Uscite per Anno</h3>
        </div>
        <div class="card-body">
          <BarChart :data="chartData.perYear" />
          <strong class="mt-2 d-block">
            Saldo Totale Ad Oggi (esclusi introiti e spese future):
            {{ currency(chartData.saldoToday) }}
          </strong>
        </div>
      </div>

      <template v-for="(item, i) in chartData.perDayBySign" :key="i">
        <div v-if="item.data.labels.length" class="card mb-3">
          <div class="card-header">
            <h3 class="card-title mb-0 fs-6">{{ item.cat }} medie giornaliere per tipologia</h3>
          </div>
          <div class="card-body">
            <BarChart :data="item.data" />
          </div>
        </div>
      </template>

      <template v-for="(item, i) in chartData.perMonthBySign" :key="i">
        <div v-if="item.byYear.length" class="card mb-3">
          <div class="card-header">
            <h3 class="card-title mb-0 fs-6">{{ item.cat }} mensili per tipologia</h3>
          </div>
          <div v-for="yd in item.byYear" :key="yd.year" class="card-body">
            <h4>Anno {{ yd.year }}</h4>
            <LineChart :data="yd.data" />
          </div>
        </div>
      </template>
    </template>
  </div>
</template>
