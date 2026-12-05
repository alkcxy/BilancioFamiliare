<script setup lang="ts">
import { ref, watch, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useOperationsStore } from '../../stores/operations'
import { operationService } from '../../services/operationService'
import { typeService } from '../../services/typeService'
import { filterByOr } from '../../utils/operationsGrouping'
import { buildChartData } from '../../utils/chartData'
import { yearVsIncome, limitsVsIncome, isConsolidatedYear } from '../../utils/periodSummary'
import { savingsVsLimits } from '../../utils/savingsVsLimits'
import { currency } from '../../utils/format'
import FilterTypes from '../FilterTypes.vue'
import SpendingVsIncomeBar from '../../components/SpendingVsIncomeBar.vue'
import SavingsVsLimitsCard from '../../components/SavingsVsLimitsCard.vue'
import LineChart from '../../components/charts/LineChart.vue'
import NavigationYear from './NavigationYear.vue'
import TitleYear from './TitleYear.vue'
import TableYear from './TableYear.vue'
import type { Type } from '../../types'

const route = useRoute()
const store = useOperationsStore()

const year = computed(() => parseInt(route.params.year as string))

const selectedTypes = ref<Type[]>([])
const allTypes = ref<Type[]>([])
const failed = ref(false)

const allOps = computed(() => store.byYear.get(year.value) ?? [])
const allOpsPrev = computed(() => store.byYear.get(year.value - 1) ?? [])

// rolling window for current/future years: current year + previous year,
// regardless of the year being viewed (a far future year has no ops of its own)
const currentYear = new Date().getFullYear()
const yearsToLoad = computed(() => [...new Set([year.value, year.value - 1, currentYear, currentYear - 1])])
const windowOps = computed(() => yearsToLoad.value.flatMap((y) => store.byYear.get(y) ?? []))

const filteredOps = computed(() =>
  selectedTypes.value.length ? filterByOr(allOps.value, 'type.id', selectedTypes.value) : allOps.value,
)
const filteredOpsPrev = computed(() =>
  selectedTypes.value.length ? filterByOr(allOpsPrev.value, 'type.id', selectedTypes.value) : allOpsPrev.value,
)

const yearBar = computed(() => yearVsIncome(allOps.value))
const limitsBar = computed(() => limitsVsIncome(allOps.value, year.value, windowOps.value, new Date(), allTypes.value))
const limitsBarTitle = computed(() =>
  isConsolidatedYear(year.value)
    ? `Limiti di spesa ${year.value} vs stipendio medio ${year.value}`
    : `Limiti di spesa ${year.value} vs stipendio medio (12 mesi)`,
)
// the savings card needs the full types list (master_type_id, disabled), so it
// renders only once getList has resolved
const savingsCard = computed(() => savingsVsLimits(allOps.value, allTypes.value, year.value))
const chartData = computed(() => buildChartData(filteredOps.value))
const saldoAnno = computed(() =>
  filteredOps.value.reduce((acc, o) => acc + (o.sign === '+' ? o.amount : -o.amount), 0),
)

watch(
  year,
  () => {
    failed.value = false
    Promise.all([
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
</script>

<template>
  <div>
    <TitleYear :year="year" />
    <NavigationYear :year="year" />
    <SpendingVsIncomeBar
      :title="`Anno ${year} vs entrate ${year}`"
      :income-ref="yearBar.incomeRef"
      :total-spending="yearBar.totalSpending"
      :by-type="yearBar.byType"
      :over="yearBar.over"
    />
    <SpendingVsIncomeBar
      :title="limitsBarTitle"
      :income-ref="limitsBar.incomeRef"
      :total-spending="limitsBar.totalLimit"
      :by-type="limitsBar.byType"
      :over="limitsBar.over"
    />
    <SavingsVsLimitsCard v-if="allTypes.length" :title="`Risparmi sui limiti di spesa ${year}`" :summary="savingsCard" />
    <div v-if="allOps.length" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Entrate/Uscite per Mese — Anno {{ year }}</h3>
      </div>
      <div class="card-body">
        <template v-for="(item, i) in chartData.perMonthBySign" :key="i">
          <h4>{{ item.cat }}</h4>
          <div v-for="yd in item.byYear" :key="yd.year">
            <LineChart :data="yd.data" />
          </div>
        </template>
        <strong class="mt-2 d-block">Saldo totale anno {{ year }}: {{ currency(saldoAnno) }}</strong>
      </div>
    </div>
    <FilterTypes @changed="selectedTypes = $event" />
    <div v-if="failed" class="alert alert-danger">
      Impossibile caricare le operazioni. Ricarica la pagina.
    </div>
    <TableYear :operations="filteredOps" :operations-prev="filteredOpsPrev" :year="year" />
  </div>
</template>
