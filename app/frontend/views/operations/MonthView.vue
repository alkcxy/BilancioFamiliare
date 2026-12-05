<script setup lang="ts">
import { ref, watch, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useOperationsStore } from '../../stores/operations'
import { operationService } from '../../services/operationService'
import { typeService } from '../../services/typeService'
import { filterByOr } from '../../utils/operationsGrouping'
import { buildChartData } from '../../utils/chartData'
import { monthVsAvgIncome, isConsolidatedYear } from '../../utils/periodSummary'
import { savingsVsLimits } from '../../utils/savingsVsLimits'
import { MONTHS } from '../../utils/months'
import FilterTypes from '../FilterTypes.vue'
import SpendingVsIncomeBar from '../../components/SpendingVsIncomeBar.vue'
import SavingsVsLimitsCard from '../../components/SavingsVsLimitsCard.vue'
import MonthSpendingTop from '../../components/MonthSpendingTop.vue'
import BarChart from '../../components/charts/BarChart.vue'
import NavigationMonth from './NavigationMonth.vue'
import TitleMonth from './TitleMonth.vue'
import TableMonth from './TableMonth.vue'
import type { Type } from '../../types'

const route = useRoute()
const store = useOperationsStore()

const year = computed(() => parseInt(route.params.year as string))
const month = computed(() => parseInt(route.params.month as string))

const selectedTypes = ref<Type[]>([])
const allTypes = ref<Type[]>([])
const failed = ref(false)

const allOps = computed(() => (store.byYear.get(year.value) ?? []).filter((o) => o.month === month.value))
// window for the income reference: the viewed year + previous year (for
// consolidated years) and the current year + previous year (for the
// trailing 12-month average used by current/future periods)
const currentYear = new Date().getFullYear()
const yearsToLoad = computed(() => [...new Set([year.value, year.value - 1, currentYear, currentYear - 1])])
const windowOps = computed(() => yearsToLoad.value.flatMap((y) => store.byYear.get(y) ?? []))

const filteredOps = computed(() =>
  selectedTypes.value.length ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)

const monthBar = computed(() => monthVsAvgIncome(allOps.value, windowOps.value, year.value, month.value))
const monthBarTitle = computed(() =>
  isConsolidatedYear(year.value)
    ? `${MONTHS[month.value - 1].name} ${year.value} vs media entrate ${year.value}`
    : `${MONTHS[month.value - 1].name} ${year.value} vs media entrate (12 mesi)`,
)
// the savings card needs the full types list (master_type_id, disabled), so it
// renders only once getList has resolved
const savingsCard = computed(() => savingsVsLimits(allOps.value, allTypes.value, year.value, month.value))
const savingsCardTitle = computed(() => `Risparmi sui limiti di spesa — ${MONTHS[month.value - 1].name} ${year.value}`)
const chartData = computed(() => buildChartData(filteredOps.value))

watch(
  [year, month],
  () => {
    failed.value = false
    Promise.all([
      operationService.month(year.value, month.value),
      ...yearsToLoad.value.map((y) => operationService.year(y)),
      typeService.getList().then((ts) => {
        allTypes.value = ts
      }),
    ]).catch(() => {
      failed.value = true
    })
  },
  { immediate: true },
)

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
      :title="monthBarTitle"
      :income-ref="monthBar.incomeRef"
      :total-spending="monthBar.totalSpending"
      :by-type="monthBar.byType"
      :over="monthBar.over"
    />
    <MonthSpendingTop :year="year" :month="month" />
    <SavingsVsLimitsCard v-if="allTypes.length" :title="savingsCardTitle" :summary="savingsCard" />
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
    <FilterTypes @changed="selectedTypes = $event" />
    <div v-if="failed" class="alert alert-danger">
      Impossibile caricare le operazioni. Ricarica la pagina.
    </div>
    <TableMonth :operations="filteredOps" @destroy="destroy" />
  </div>
</template>
