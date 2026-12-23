<script setup lang="ts">
import { ref, watch, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useOperationsStore } from '../../stores/operations'
import { useTypeFilterStore } from '../../stores/typeFilter'
import { operationService } from '../../services/operationService'
import { transferService } from '../../services/transferService'
import { filterByOr } from '../../utils/operationsGrouping'
import { currency } from '../../utils/format'
import FilterTypes from '../FilterTypes.vue'
import SpendingVsIncomeBar from '../../components/SpendingVsIncomeBar.vue'
import MonthSpendingTop from '../../components/MonthSpendingTop.vue'
import SavingsVsLimitsCard from '../../components/SavingsVsLimitsCard.vue'
import BarChart from '../../components/charts/BarChart.vue'
import NavigationYear from './NavigationYear.vue'
import TitleYear from './TitleYear.vue'
import TableYear from './TableYear.vue'
import TransfersCalendarCard from '../../components/TransfersCalendarCard.vue'
import type { CalendarTransfer, ChartDatasets, PeriodSummary, Type } from '../../types'

const route = useRoute()
const store = useOperationsStore()

const year = computed(() => parseInt(route.params.year as string))

const typeFilter = useTypeFilterStore()
const failed = ref(false)
const summary = ref<PeriodSummary | null>(null)
const transfers = ref<CalendarTransfer[]>([])
const transfersError = ref('')

const allOps = computed(() => store.byYear.get(year.value) ?? [])
const allOpsPrev = computed(() => store.byYear.get(year.value - 1) ?? [])

// only the categories actually used in the viewed year; a selected category
// that is not among them is discarded from the effective filter
const availableTypes = computed(() => {
  const map = new Map<number, Type>()
  for (const o of allOps.value) if (o.type) map.set(o.type.id, o.type as Type)
  return [...map.values()]
})
const selectedTypes = computed(() => availableTypes.value.filter((t) => typeFilter.selectedTypeIds.includes(t.id)))

// rolling window for the chart and the savings card: current year + previous year
const currentYear = new Date().getFullYear()
const yearsToLoad = computed(() => [...new Set([year.value, year.value - 1, currentYear, currentYear - 1])])

const filteredOps = computed(() =>
  selectedTypes.value.length ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)
const filteredOpsPrev = computed(() =>
  selectedTypes.value.length ? filterByOr(allOpsPrev.value, 'type.id', selectedTypes.value) : allOpsPrev.value,
)

const limitsBarTitle = computed(() =>
  summary.value?.consolidated
    ? `Limiti di spesa ${year.value} vs stipendio medio ${year.value}`
    : `Limiti di spesa ${year.value} vs stipendio medio (12 mesi)`,
)
const charts = ref<ChartDatasets | null>(null)

const chartData = computed(() => charts.value?.per_month_by_sign ?? [])
const saldoAnno = computed(() =>
  filteredOps.value.reduce((acc, o) => acc + (o.sign === '+' ? o.amount : -o.amount), 0),
)

function loadCharts() {
  const typeIds = selectedTypes.value.map((t) => t.id)
  return operationService.chartData([year.value], typeIds.length ? typeIds : undefined).then((c) => {
    charts.value = c
  })
}

function loadAll() {
  failed.value = false
  loadTransfers()
  // keep the previous summary/charts visible while reloading, to avoid flicker
  Promise.all([
    ...yearsToLoad.value.map((y) => operationService.year(y)),
    operationService.periodSummary(year.value).then((s) => {
      summary.value = s
    }),
    loadCharts(),
  ]).catch(() => {
    failed.value = true
  })
}

watch(year, loadAll, { immediate: true })

// the transfers section is independent: a failure there must not mark the
// whole view as failed, so it loads outside the Promise.all above
function loadTransfers() {
  transfers.value = []
  transferService.calendarYear(year.value).then(
    (rows) => { transfers.value = rows },
    () => { /* the section stays hidden when the endpoint is unreachable */ },
  )
}

async function transferDestroy(id: number) {
  if (!confirm('Sei sicuro?')) return
  await transferService.destroy(id)
  await loadAll()
}

async function transferRealize(payload: { id: number; date: string }) {
  transfersError.value = ''
  try {
    await transferService.realize(payload.id, payload.date)
    await loadAll()
  } catch (e) {
    transfersError.value = e instanceof Error ? e.message : 'Errore di conferma.'
  }
}

async function transferSuppress(payload: { id: number; date: string }) {
  if (!confirm('Eliminare questa occorrenza prevista?')) return
  transfersError.value = ''
  try {
    await transferService.suppress(payload.id, payload.date)
    await loadAll()
  } catch (e) {
    transfersError.value = e instanceof Error ? e.message : 'Errore di eliminazione.'
  }
}
// live updates via ActionCable mutate the store: reload summary and charts
// (the initial getMax does not bump version, so it does not refire this watch)
watch(() => store.version, loadAll)

// reload charts when the type filter changes (debounced like the home view)
let chartsTimer: ReturnType<typeof setTimeout> | null = null
watch(() => selectedTypes.value.map((t) => t.id).join(','), () => {
  if (chartsTimer) clearTimeout(chartsTimer)
  chartsTimer = setTimeout(() => {
    chartsTimer = null
    loadCharts().catch(() => {
      failed.value = true
    })
  }, 300)
})
</script>

<template>
  <div>
    <TitleYear :year="year" />
    <NavigationYear :year="year" />
    <template v-if="summary">
      <div v-if="summary.income_by_user?.length" class="row">
        <div v-for="u in summary.income_by_user" :key="u.user_id" class="col-md-6">
          <div class="card mb-3">
            <div class="card-header">
              <h3 class="card-title mb-0 fs-6">Entrate {{ year }} — {{ u.name ?? '—' }}</h3>
            </div>
            <div class="card-body"><strong>{{ currency(u.amount) }}</strong></div>
          </div>
        </div>
      </div>
      <SpendingVsIncomeBar
        :title="`Anno ${year} vs entrate ${year}`"
        :income-ref="summary.spending.income_ref"
        :total-spending="summary.spending.total_spending"
        :by-type="summary.spending.by_type"
        :over="summary.spending.over"
      />
      <SpendingVsIncomeBar
        :title="limitsBarTitle"
        :income-ref="summary.limits.income_ref"
        :total-spending="summary.limits.total_limit"
        :by-type="summary.limits.by_type"
        :over="summary.limits.over"
      />
    </template>
    <MonthSpendingTop
      v-if="summary"
      :year-top="summary.spending_top.year"
      :year-with-roof="summary.spending_top.year_with_roof"
      :year-no-roof="summary.spending_top.year_no_roof"
      :year="year"
    />
    <SavingsVsLimitsCard v-if="summary" :title="`Risparmi sui limiti di spesa ${year}`" :summary="summary.savings" />
    <FilterTypes
      v-if="allOps.length"
      :available="availableTypes"
      @changed="typeFilter.set($event.map((t) => t.id))"
    />
    <div v-if="allOps.length" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Entrate/Uscite per Mese — Anno {{ year }}</h3>
      </div>
      <div class="card-body">
        <template v-for="(item, i) in chartData" :key="i">
          <h4>{{ item.cat }}</h4>
          <div v-for="yd in item.by_year" :key="yd.year">
            <BarChart :data="yd.data" />
          </div>
        </template>
        <strong class="mt-2 d-block">Saldo totale anno {{ year }}: {{ currency(saldoAnno) }}</strong>
      </div>
    </div>
    <div v-if="failed" class="alert alert-danger">
      Impossibile caricare le operazioni. Ricarica la pagina.
    </div>
    <div v-if="transfersError" class="alert alert-danger">
      {{ transfersError }}
    </div>
    <TableYear :operations="filteredOps" :operations-prev="filteredOpsPrev" :year="year" />
    <TransfersCalendarCard
      :transfers="transfers"
      @destroy="transferDestroy"
      @realize="transferRealize"
      @suppress="transferSuppress"
    />
  </div>
</template>
