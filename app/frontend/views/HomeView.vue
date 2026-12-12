<script setup lang="ts">
import { ref, computed, onMounted, onUnmounted, watch } from 'vue'
import { useOperationsStore } from '../stores/operations'
import { operationService } from '../services/operationService'
import { accountService } from '../services/accountService'
import { MONTHS } from '../utils/months'
import { currency } from '../utils/format'
import FilterYears from './FilterYears.vue'
import FilterTypes from './FilterTypes.vue'
import MonthSpendingTop from '../components/MonthSpendingTop.vue'
import SpendingVsIncomeBar from '../components/SpendingVsIncomeBar.vue'
import SavingsVsLimitsCard from '../components/SavingsVsLimitsCard.vue'
import AccountsOverview from '../components/AccountsOverview.vue'
import ForecastCard from '../components/ForecastCard.vue'
import BarChart from '../components/charts/BarChart.vue'
import LineChart from '../components/charts/LineChart.vue'
import type { ChartDatasets, PeriodSummary, Type, SpendingVsIncome, AccountSummary, Forecast } from '../types'

const store = useOperationsStore()

const selectedYears = ref<number[]>([])
const selectedTypes = ref<Type[]>([])
const failed = ref(false)
const spendingVsIncome = ref<SpendingVsIncome | null>(null)
const forecast = ref<Forecast | null>(null)
const yearSummary = ref<PeriodSummary | null>(null)
const monthSummary = ref<PeriodSummary | null>(null)
const charts = ref<ChartDatasets | null>(null)
const accountsSummary = ref<AccountSummary | null>(null)
const summaryFailed = ref(false)
const loading = ref(true)

const now = new Date()
const currentYear = now.getFullYear()
const currentMonth = now.getMonth() + 1

const currentYearOps = computed(() => store.byYear.get(currentYear) ?? [])
const currentMonthOps = computed(() => currentYearOps.value.filter((o) => o.month === currentMonth))
const savingsYearCard = computed(() => yearSummary.value?.savings ?? null)
const savingsMonthCard = computed(() => monthSummary.value?.savings ?? null)
const savingsYearTitle = `Risparmi sui limiti di spesa ${currentYear}`
const savingsMonthTitle = computed(() => `Risparmi sui limiti di spesa — ${MONTHS[currentMonth - 1].name} ${currentYear}`)
const chartData = computed(() => charts.value)

async function loadSummary() {
  summaryFailed.value = false
  const [svi, ys, ms, fc] = await Promise.allSettled([
    operationService.spendingVsIncome(),
    operationService.periodSummary(currentYear),
    operationService.periodSummary(currentYear, currentMonth),
    operationService.forecast(),
  ])
  if (svi.status === 'fulfilled') spendingVsIncome.value = svi.value
  if (ys.status === 'fulfilled') yearSummary.value = ys.value
  if (ms.status === 'fulfilled') monthSummary.value = ms.value
  if (fc.status === 'fulfilled') forecast.value = fc.value
  if (svi.status === 'rejected' || ys.status === 'rejected' || ms.status === 'rejected' || fc.status === 'rejected') {
    summaryFailed.value = true
  }
}

async function loadCharts() {
  const years = selectedYears.value.length ? selectedYears.value : [currentYear]
  const typeIds = selectedTypes.value.map((t) => t.id)
  charts.value = await operationService.chartData(years, typeIds.length ? typeIds : undefined)
}

async function loadAccountsSummary() {
  try {
    accountsSummary.value = await accountService.summary()
  } catch {
    accountsSummary.value = null
  }
}

onMounted(async () => {
  try {
    await Promise.all([
      loadSummary(),
      loadCharts().catch(() => (failed.value = true)),
      loadAccountsSummary(),
      operationService.year(currentYear).catch(() => (failed.value = true)),
    ])
  } finally {
    loading.value = false
  }
})
// live updates via ActionCable mutate the store: refresh the summary and the charts too
// (the initial getMax does not bump version, so it does not refire this watch)
watch(() => store.version, () => {
  loadSummary()
  loadCharts().catch(() => (failed.value = true))
  loadAccountsSummary()
})

onUnmounted(() => {
  if (chartsTimer) clearTimeout(chartsTimer)
})

const allOps = computed(() => selectedYears.value.flatMap((y) => store.byYear.get(y) ?? []))

function onYearsChanged(years: number[]) {
  selectedYears.value = years
  failed.value = false
  Promise.all(years.map((y) => operationService.year(y)))
    .then(() => loadCharts())
    .catch(() => {
      failed.value = true
    })
}

let chartsTimer: ReturnType<typeof setTimeout> | null = null
watch(selectedTypes, () => {
  if (chartsTimer) clearTimeout(chartsTimer)
  chartsTimer = setTimeout(() => {
    chartsTimer = null
    loadCharts().catch(() => (failed.value = true))
  }, 300)
})
</script>

<template>
  <div>
    <div class="page-header">
      <h1>Grafici generali</h1>
    </div>

    <div v-if="loading" class="text-muted">Caricamento…</div>

    <template v-else>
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

    <AccountsOverview v-if="accountsSummary" :summary="accountsSummary" />

    <ForecastCard v-if="forecast" :forecast="forecast" />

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

    <template v-if="savingsYearCard && savingsMonthCard">
      <SavingsVsLimitsCard :title="savingsYearTitle" :summary="savingsYearCard" />
      <SavingsVsLimitsCard :title="savingsMonthTitle" :summary="savingsMonthCard" />
    </template>

    <MonthSpendingTop
      v-if="monthSummary"
      :month-top="monthSummary.spending_top.month"
      :year-top="monthSummary.spending_top.year"
      :year-with-roof="monthSummary.spending_top.year_with_roof"
      :year-no-roof="monthSummary.spending_top.year_no_roof"
      :year="currentYear"
      :month="currentMonth"
    />
    </template>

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
          <BarChart v-if="chartData" :data="chartData.per_year" />
          <strong class="mt-2 d-block">
            Saldo Totale Ad Oggi (esclusi introiti e spese future):
            {{ currency(chartData?.saldo_today ?? 0) }}
          </strong>
        </div>
      </div>

      <template v-for="(item, i) in chartData?.per_day_by_sign ?? []" :key="i">
        <div v-if="item.data.labels.length" class="card mb-3">
          <div class="card-header">
            <h3 class="card-title mb-0 fs-6">{{ item.cat }} medie giornaliere per tipologia</h3>
          </div>
          <div class="card-body">
            <BarChart :data="item.data" />
          </div>
        </div>
      </template>

      <template v-for="(item, i) in chartData?.per_month_by_sign ?? []" :key="i">
        <div v-if="item.by_year.length" class="card mb-3">
          <div class="card-header">
            <h3 class="card-title mb-0 fs-6">{{ item.cat }} mensili per tipologia</h3>
          </div>
          <div v-for="yd in item.by_year" :key="yd.year" class="card-body">
            <h4>Anno {{ yd.year }}</h4>
            <LineChart :data="yd.data" />
          </div>
        </div>
      </template>
    </template>
  </div>
</template>
