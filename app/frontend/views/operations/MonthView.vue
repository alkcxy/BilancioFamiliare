<script setup lang="ts">
import { ref, watch, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useOperationsStore } from '../../stores/operations'
import { operationService } from '../../services/operationService'
import { filterByOr } from '../../utils/operationsGrouping'
import { MONTHS } from '../../utils/months'
import FilterTypes from '../FilterTypes.vue'
import SpendingVsIncomeBar from '../../components/SpendingVsIncomeBar.vue'
import SavingsVsLimitsCard from '../../components/SavingsVsLimitsCard.vue'
import MonthSpendingTop from '../../components/MonthSpendingTop.vue'
import NavigationMonth from './NavigationMonth.vue'
import TitleMonth from './TitleMonth.vue'
import TableMonth from './TableMonth.vue'
import type { PeriodSummary, Type } from '../../types'

const route = useRoute()
const store = useOperationsStore()

const year = computed(() => parseInt(route.params.year as string))
const month = computed(() => parseInt(route.params.month as string))

const selectedTypes = ref<Type[]>([])
const failed = ref(false)
const summary = ref<PeriodSummary | null>(null)

const allOps = computed(() => (store.byYear.get(year.value) ?? []).filter((o) => o.month === month.value))
// window for the charts and the savings card: the viewed year + previous year
// and the current year + previous year
const currentYear = new Date().getFullYear()
const yearsToLoad = computed(() => [...new Set([year.value, year.value - 1, currentYear, currentYear - 1])])

const filteredOps = computed(() =>
  selectedTypes.value.length ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)

const monthBarTitle = computed(() =>
  summary.value?.consolidated
    ? `${MONTHS[month.value - 1].name} ${year.value} vs media entrate ${year.value}`
    : `${MONTHS[month.value - 1].name} ${year.value} vs media entrate (12 mesi)`,
)
const savingsCardTitle = computed(() => `Risparmi sui limiti di spesa — ${MONTHS[month.value - 1].name} ${year.value}`)

let initialLoad = true
function loadAll() {
  failed.value = false
  // keep the previous summary visible while reloading, to avoid flicker
  Promise.all([
    operationService.month(year.value, month.value),
    ...yearsToLoad.value.map((y) => operationService.year(y)),
    operationService.periodSummary(year.value, month.value).then((s) => {
      summary.value = s
    }),
  ])
    .catch(() => {
      failed.value = true
    })
    .finally(() => {
      initialLoad = false
    })
}

watch([year, month], loadAll, { immediate: true })
// live updates via ActionCable mutate the store: reload the summary
// ignore the fire caused by the initial getMax populating maxByYear while the
// immediate watch above is already loading
watch(() => store.maxByYear, () => {
  if (initialLoad) return
  loadAll()
})

async function destroy(id: number) {
  if (!confirm('Sei sicuro?')) return
  await operationService.destroy(id)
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
    <FilterTypes @changed="selectedTypes = $event" />
    <div v-if="failed" class="alert alert-danger">
      Impossibile caricare le operazioni. Ricarica la pagina.
    </div>
    <TableMonth :operations="filteredOps" @destroy="destroy" />
  </div>
</template>
