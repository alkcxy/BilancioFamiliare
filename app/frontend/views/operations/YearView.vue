<script setup lang="ts">
import { ref, watch, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useOperationsStore } from '../../stores/operations'
import { useTypeFilterStore } from '../../stores/typeFilter'
import { operationService } from '../../services/operationService'
import { transferService } from '../../services/transferService'
import { filterByOr, filterTransfersByTypes, UNCATEGORIZED_TRANSFERS_TYPE_ID } from '../../utils/operationsGrouping'
import { currency } from '../../utils/format'
import FilterTypes from '../FilterTypes.vue'
import SpendingVsIncomeBar from '../../components/SpendingVsIncomeBar.vue'
import MonthSpendingTop from '../../components/MonthSpendingTop.vue'
import SavingsVsLimitsCard from '../../components/SavingsVsLimitsCard.vue'
import BarChart from '../../components/charts/BarChart.vue'
import NavigationYear from './NavigationYear.vue'
import TitleYear from './TitleYear.vue'
import TableYear from './TableYear.vue'
import type { CalendarTransfer, ChartDatasets, PeriodSummary, Type } from '../../types'

const route = useRoute()
const store = useOperationsStore()

const year = computed(() => parseInt(route.params.year as string))

const typeFilter = useTypeFilterStore()
const failed = ref(false)
const summary = ref<PeriodSummary | null>(null)
const transfers = ref<CalendarTransfer[]>([])
const transfersPrev = ref<CalendarTransfer[]>([])

const allOps = computed(() => store.byYear.get(year.value) ?? [])
const allOpsPrev = computed(() => store.byYear.get(year.value - 1) ?? [])

// only the categories actually used in the viewed year (operations and
// transfers); a selected category that is not among them is discarded from
// the effective filter
const availableTypes = computed(() => {
  const map = new Map<number, Type>()
  for (const o of allOps.value) if (o.type) map.set(o.type.id, o.type as Type)
  for (const t of transfers.value) if (t.type) map.set(t.type.id, t.type as Type)
  return [...map.values()]
})
const selectedTypes = computed(() => availableTypes.value.filter((t) => typeFilter.selectedTypeIds.includes(t.id)))
const uncategorizedSelected = computed(() => typeFilter.selectedTypeIds.includes(UNCATEGORIZED_TRANSFERS_TYPE_ID))
// the sentinel keeps the filter active even with no real category selected:
// alone it matches no operation and keeps only the uncategorized transfers
const filterActive = computed(() => selectedTypes.value.length > 0 || uncategorizedSelected.value)
const effectiveFilterIds = computed(() => [
  ...selectedTypes.value.map((t) => t.id),
  ...(uncategorizedSelected.value ? [UNCATEGORIZED_TRANSFERS_TYPE_ID] : []),
])

// rolling window for the chart and the savings card: current year + previous year
const currentYear = new Date().getFullYear()
const yearsToLoad = computed(() => [...new Set([year.value, year.value - 1, currentYear, currentYear - 1])])

const filteredOps = computed(() =>
  filterActive.value ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)
const filteredOpsPrev = computed(() =>
  filterActive.value ? filterByOr(allOpsPrev.value, 'type.id', selectedTypes.value) : allOpsPrev.value,
)

// the category filter applies to transfers too: with an active filter only
// the transfers of the selected categories stay; the sentinel keeps the
// uncategorized ones
const filteredTransfers = computed(() =>
  filterTransfersByTypes(transfers.value, effectiveFilterIds.value),
)
const filteredTransfersPrev = computed(() =>
  filterTransfersByTypes(transfersPrev.value, effectiveFilterIds.value),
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
  return operationService.chartData([year.value], typeIds.length ? typeIds : undefined, undefined, uncategorizedSelected.value).then((c) => {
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

// the transfers feed the year matrix: a failure there must not mark the
// whole view as failed, so it loads outside the Promise.all above
function loadTransfers() {
  transfers.value = []
  transfersPrev.value = []
  transferService.calendarYear(year.value).then(
    (rows) => { transfers.value = rows },
    () => { /* the matrix shows operations only when the endpoint is unreachable */ },
  )
  // the previous-year balances compare against the previous-year transfers too
  transferService.calendarYear(year.value - 1).then(
    (rows) => { transfersPrev.value = rows },
    () => { /* previous-year balances fall back to operations only */ },
  )
}
// live updates via ActionCable mutate the store: reload summary and charts
// (the initial getMax does not bump version, so it does not refire this watch)
watch(() => store.version, loadAll)

// reload charts when the effective filter changes (sentinel included), debounced
let chartsTimer: ReturnType<typeof setTimeout> | null = null
watch(() => effectiveFilterIds.value.join(','), () => {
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
      v-if="allOps.length || transfers.length"
      :available="availableTypes"
      :with-uncategorized-transfers="true"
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
    <TableYear :operations="filteredOps" :operations-prev="filteredOpsPrev" :transfers="filteredTransfers" :transfers-prev="filteredTransfersPrev" :year="year" />
  </div>
</template>
