<script setup lang="ts">
import { ref, watch, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useOperationsStore } from '../../stores/operations'
import { useTypeFilterStore } from '../../stores/typeFilter'
import { operationService } from '../../services/operationService'
import { transferService } from '../../services/transferService'
import { filterByOr, filterTransfersByTypes, UNCATEGORIZED_TRANSFERS_TYPE_ID } from '../../utils/operationsGrouping'
import { MONTHS } from '../../utils/months'
import FilterTypes from '../FilterTypes.vue'
import SpendingVsIncomeBar from '../../components/SpendingVsIncomeBar.vue'
import SavingsVsLimitsCard from '../../components/SavingsVsLimitsCard.vue'
import MonthSpendingTop from '../../components/MonthSpendingTop.vue'
import BarChart from '../../components/charts/BarChart.vue'
import NavigationMonth from './NavigationMonth.vue'
import TitleMonth from './TitleMonth.vue'
import TableMonth from './TableMonth.vue'
import type { CalendarTransfer, ChartDatasets, PeriodSummary, Type } from '../../types'

const route = useRoute()
const store = useOperationsStore()

const year = computed(() => parseInt(route.params.year as string))
const month = computed(() => parseInt(route.params.month as string))

const typeFilter = useTypeFilterStore()
const failed = ref(false)
const realizeError = ref('')
const summary = ref<PeriodSummary | null>(null)
const charts = ref<ChartDatasets | null>(null)
const transfers = ref<CalendarTransfer[]>([])

const chartDay = computed(() => charts.value?.per_day ?? null)

function loadCharts() {
  const typeIds = selectedTypes.value.map((t) => t.id)
  return operationService.chartData([year.value], typeIds.length ? typeIds : undefined, month.value, uncategorizedSelected.value).then((c) => {
    charts.value = c
  })
}

const allOps = computed(() => (store.byYear.get(year.value) ?? []).filter((o) => o.month === month.value))

// only the categories actually used in the viewed month (operations and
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
// only the viewed year is read from the store on this page (table + modal);
// the cards come from period_summary server-side
const yearsToLoad = computed(() => [year.value])

const filteredOps = computed(() =>
  filterActive.value ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)

// the category filter applies to transfers too: with an active filter only
// the transfers of the selected categories stay; the sentinel keeps the
// uncategorized ones
const filteredTransfers = computed(() =>
  filterTransfersByTypes(transfers.value, effectiveFilterIds.value),
)

const monthBarTitle = computed(() =>
  summary.value?.consolidated
    ? `${MONTHS[month.value - 1].name} ${year.value} vs media entrate ${year.value}`
    : `${MONTHS[month.value - 1].name} ${year.value} vs media entrate (12 mesi)`,
)
const savingsCardTitle = computed(() => `Risparmi sui limiti di spesa — ${MONTHS[month.value - 1].name} ${year.value}`)

function loadAll() {
  failed.value = false
  loadTransfers()
  // keep the previous summary visible while reloading, to avoid flicker
  Promise.all([
    operationService.month(year.value, month.value),
    ...yearsToLoad.value.map((y) => operationService.year(y)),
    operationService.periodSummary(year.value, month.value).then((s) => {
      summary.value = s
    }),
    loadCharts(),
  ]).catch(() => {
    failed.value = true
  })
}

watch([year, month], loadAll, { immediate: true })

// the transfers section is independent: a failure there must not mark the
// whole view as failed, so it loads outside the Promise.all above
function loadTransfers() {
  transfers.value = []
  transferService.calendarMonth(year.value, month.value).then(
    (rows) => { transfers.value = rows },
    () => { /* the section stays hidden when the endpoint is unreachable */ },
  )
}
// live updates via ActionCable mutate the store: reload the summary
// (the initial getMax does not bump version, so it does not refire this watch)
watch(() => store.version, loadAll)

// reload the day chart when the effective filter changes (sentinel included), debounced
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

async function destroy(id: number) {
  if (!confirm('Sei sicuro?')) return
  await operationService.destroy(id)
}

async function realize(payload: { id: number; date: string }) {
  await plannedAction(() => operationService.realize(payload.id, payload.date), 'Errore di conferma.')
}

async function suppress(payload: { id: number; date: string }) {
  if (!confirm('Eliminare questa occorrenza prevista?')) return
  await plannedAction(() => operationService.suppress(payload.id, payload.date), 'Errore di eliminazione.')
}

async function plannedAction(action: () => Promise<unknown>, fallback: string) {
  realizeError.value = ''
  try {
    await action()
    // the server no longer projects that date as planned: refetch the year
    store.invalidateYear(year.value)
    await loadAll()
  } catch (e) {
    realizeError.value = e instanceof Error ? e.message : fallback
  }
}

async function transferDestroy(id: number) {
  if (!confirm('Sei sicuro?')) return
  await transferService.destroy(id)
  await loadAll()
}

async function transferRealize(payload: { id: number; date: string }) {
  realizeError.value = ''
  try {
    await transferService.realize(payload.id, payload.date)
    await loadAll()
  } catch (e) {
    realizeError.value = e instanceof Error ? e.message : 'Errore di conferma.'
  }
}

async function transferSuppress(payload: { id: number; date: string }) {
  if (!confirm('Eliminare questa occorrenza prevista?')) return
  realizeError.value = ''
  try {
    await transferService.suppress(payload.id, payload.date)
    await loadAll()
  } catch (e) {
    realizeError.value = e instanceof Error ? e.message : 'Errore di eliminazione.'
  }
}
</script>

<template>
  <div>
    <TitleMonth :year="year" :month="month" />
    <NavigationMonth :year="year" :month="month" />
    <SpendingVsIncomeBar
      v-if="summary"
      :title="monthBarTitle"
      :income-ref="summary.spending.income_ref"
      :total-spending="summary.spending.total_spending"
      :by-type="summary.spending.by_type"
      :over="summary.spending.over"
    />
    <MonthSpendingTop
      v-if="summary?.spending_top.month"
      :month-top="summary.spending_top.month"
      :year="year"
      :month="month"
    />
    <SavingsVsLimitsCard v-if="summary" :title="savingsCardTitle" :summary="summary.savings" />
    <FilterTypes
      v-if="allOps.length || transfers.length"
      :available="availableTypes"
      :with-uncategorized-transfers="true"
      @changed="typeFilter.set($event.map((t) => t.id))"
    />
    <div v-if="chartDay?.labels.length" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Entrate/Uscite per Giorno — {{ MONTHS[month - 1].name }} {{ year }}</h3>
      </div>
      <div class="card-body">
        <BarChart :data="chartDay" />
      </div>
    </div>
    <div v-if="failed" class="alert alert-danger">
      Impossibile caricare le operazioni. Ricarica la pagina.
    </div>
    <div v-if="realizeError" class="alert alert-danger">
      {{ realizeError }}
    </div>
    <TableMonth
      :operations="filteredOps"
      :transfers="filteredTransfers"
      @destroy="destroy"
      @realize="realize"
      @suppress="suppress"
      @destroy-transfer="transferDestroy"
      @realize-transfer="transferRealize"
      @suppress-transfer="transferSuppress"
    />
  </div>
</template>
