<script setup lang="ts">
import { ref, computed, onMounted, watch } from 'vue'
import { accountService } from '../../services/accountService'
import BarChart from '../../components/charts/BarChart.vue'
import { currency } from '../../utils/format'
import type { AccountFlows } from '../../types'

const MONTHS = ['Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno',
  'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre']

const currentYear = new Date().getFullYear()
const year = ref(String(currentYear))
const month = ref('')
const years = ref<number[]>([currentYear])
const flows = ref<AccountFlows | null>(null)
const failed = ref(false)

const perAccountChart = computed(() => ({
  labels: flows.value?.per_account.map((a) => a.name) ?? [],
  datasets: [
    { label: 'Entrate', data: flows.value?.per_account.map((a) => a.in) ?? [], backgroundColor: '#198754' },
    { label: 'Uscite', data: flows.value?.per_account.map((a) => a.out) ?? [], backgroundColor: '#dc3545' },
  ],
}))

const betweenChart = computed(() => ({
  labels: flows.value?.between_accounts.map((r) => `${r.from_name} → ${r.to_name}`) ?? [],
  datasets: [
    { label: 'Importo', data: flows.value?.between_accounts.map((r) => r.amount) ?? [], backgroundColor: '#0d6efd' },
  ],
}))

async function load() {
  failed.value = false
  try {
    flows.value = await accountService.flows({
      year: Number(year.value),
      month: month.value === '' ? undefined : Number(month.value),
    })
    years.value = flows.value.years
  } catch {
    failed.value = true
  }
}

onMounted(load)
watch([year, month], load)
</script>

<template>
  <div>
    <h1>Flussi di cassa</h1>
    <div class="row g-2 mb-3">
      <div class="col-auto">
        <select v-model="year" class="form-select" data-testid="flows-year" aria-label="Anno">
          <option v-for="y in years" :key="y" :value="String(y)">{{ y }}</option>
        </select>
      </div>
      <div class="col-auto">
        <select v-model="month" class="form-select" data-testid="flows-month" aria-label="Mese">
          <option value="">Intero anno</option>
          <option v-for="(name, i) in MONTHS" :key="i" :value="String(i + 1)">{{ name }}</option>
        </select>
      </div>
    </div>

    <div v-if="failed" class="alert alert-warning">Errore nel caricamento dei flussi.</div>

    <template v-if="flows">
      <div class="card mb-3">
        <div class="card-header">
          <h3 class="card-title mb-0 fs-6">Entrate e uscite per conto</h3>
        </div>
        <div class="card-body">
          <BarChart :data="perAccountChart" />
        </div>
      </div>

      <div class="card mb-3">
        <div class="card-header">
          <h3 class="card-title mb-0 fs-6">Trasferimenti tra conti</h3>
        </div>
        <div class="card-body">
          <BarChart v-if="flows.between_accounts.length" :data="betweenChart" />
          <p v-else class="text-muted">Nessun trasferimento tra conti nel periodo.</p>
          <table v-if="flows.between_accounts.length" class="table table-sm mt-3">
            <thead>
              <tr><th>Da</th><th>A</th><th class="text-end">Importo</th></tr>
            </thead>
            <tbody>
              <tr v-for="r in flows.between_accounts" :key="`${r.from_id}-${r.to_id}`">
                <td>{{ r.from_name }}</td>
                <td>{{ r.to_name }}</td>
                <td class="text-end">{{ currency(r.amount) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </template>
  </div>
</template>
