<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { withdrawalService } from '../../services/withdrawalService'
import { currency } from '../../utils/format'
import { accountBadge } from '../../utils/bankLogo'
import type { Withdrawal } from '../../types'

const withdrawals = ref<Withdrawal[]>([])

onMounted(async () => { withdrawals.value = await withdrawalService.getList() })

async function destroy(id: number) {
  if (!confirm('Eliminare questo prelievo?')) return
  await withdrawalService.destroy(id)
  withdrawals.value = withdrawals.value.filter((w) => w.id !== id)
}

// archivable = completed (manual flag or auto when remaining hit 0) and not archived yet
const archivable = (w: Withdrawal) => !w.archive && (w.complete || (w.remaining ?? 0) <= 0)

async function archive(id: number) {
  if (!confirm('Archiviare questo prelievo?')) return
  await withdrawalService.archive(id)
  withdrawals.value = withdrawals.value.filter((w) => w.id !== id)
}
</script>

<template>
  <div>
    <h1>Prelievi</h1>
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead><tr><th>Data</th><th>Note</th><th>Utente</th><th>Conto</th><th>Importo</th><th>Rimanenti</th><th>Entrata</th><th colspan="4"></th></tr></thead>
      <tbody>
        <tr v-for="w in withdrawals" :key="w.id">
          <td>{{ w.date }}</td>
          <td><pre>{{ w.note }}</pre></td>
          <td>{{ w.user.name }}</td>
          <td>
            <template v-if="w.account">
              {{ w.account.name }}
              <span v-if="accountBadge(w.account.cash)" class="badge ms-1" :class="accountBadge(w.account.cash)!.class">{{ accountBadge(w.account.cash)!.label }}</span>
            </template>
          </td>
          <td>{{ currency(w.amount) }}</td>
          <td>
            <span v-if="(w.remaining ?? 0) <= 0" class="badge bg-danger">esaurito</span>
            <template v-else><span class="badge bg-success">spendibile</span> {{ currency(w.remaining ?? 0) }}</template>
          </td>
          <td>
            <span v-if="w.income_linked" class="badge bg-info text-dark">entrata collegata</span>
            <span v-else class="text-muted">—</span>
          </td>
          <td><router-link :to="`/withdrawals/${w.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
          <td><router-link :to="`/withdrawals/${w.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button class="btn btn-sm btn-danger" @click="destroy(w.id)">🗑</button></td>
          <td><button v-if="archivable(w)" class="btn btn-sm btn-secondary" @click="archive(w.id)">Archivia</button></td>
        </tr>
      </tbody>
    </table>
    </div>
    <router-link to="/withdrawals/all" class="d-block mb-1">Mostra anche i prelievi spesi e non archiviati</router-link>
    <router-link to="/withdrawals/archive" class="d-block mb-1">Mostra solo i prelievi archiviati</router-link>
    <router-link to="/withdrawals/new" class="btn btn-primary mt-2">Nuovo Prelievo</router-link>
  </div>
</template>
