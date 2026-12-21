<script setup lang="ts">
import { ref, computed, onMounted, watch } from 'vue'
import { accountService } from '../../services/accountService'
import FlowDiagram from '../../components/FlowDiagram.vue'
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

const hasFlows = computed(() =>
  !!flows.value && (flows.value.between_accounts.length > 0
    || flows.value.per_account.some((a) => a.in > 0 || a.out > 0)),
)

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
          <h3 class="card-title mb-0 fs-6">Diagramma dei flussi</h3>
        </div>
        <div class="card-body">
          <FlowDiagram v-if="hasFlows" :accounts="flows.per_account" :links="flows.between_accounts" />
          <p v-else class="text-muted mb-0">Nessun flusso nel periodo.</p>
        </div>
      </div>

      <div v-if="flows.between_accounts.length" class="card mb-3">
        <div class="card-header">
          <h3 class="card-title mb-0 fs-6">Trasferimenti tra conti</h3>
        </div>
        <div class="card-body">
          <table class="table table-sm mb-0">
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
