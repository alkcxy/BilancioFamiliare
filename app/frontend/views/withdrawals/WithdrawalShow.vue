<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { withdrawalService } from '../../services/withdrawalService'
import { currency } from '../../utils/format'
import { accountBadge } from '../../utils/bankLogo'
import type { Withdrawal } from '../../types'

const route = useRoute()
const router = useRouter()
const w = ref<Withdrawal | null>(null)

const spent = computed(() => (w.value?.operations ?? []).filter((o) => o.sign === '-').reduce((acc, o) => acc + o.amount, 0))
const remaining = computed(() =>
  w.value ? w.value.remaining ?? w.value.amount - spent.value : 0,
)

onMounted(async () => { w.value = await withdrawalService.get(route.params.id as string) })

async function archive() {
  if (!w.value || !confirm('Archiviare questo prelievo?')) return
  await withdrawalService.archive(w.value.id)
  router.push('/withdrawals/archive')
}
</script>

<template>
  <div v-if="w">
    <h1>Prelievo n. {{ w.id }}</h1>
    <div v-if="w.complete" class="alert alert-danger">
      Questo prelievo è stato indicato come completo: tutti i soldi prelevati sono stati spesi.
    </div>
    <div v-if="w.archive" class="alert alert-danger">
      Questo prelievo è stato indicato come archiviato: tutti i soldi prelevati sono stati verificati.
    </div>
    <p><strong>Data del ritiro:</strong> {{ w.date }}</p>
    <p><strong>Utente:</strong> {{ w.user.name }}</p>
    <p v-if="w.account"><strong>Conto:</strong> {{ w.account.name }}
      <span v-if="accountBadge(w.account?.kind === 'cash')" class="badge ms-1" :class="accountBadge(w.account?.kind === 'cash')!.class">{{ accountBadge(w.account?.kind === 'cash')!.label }}</span>
    </p>
    <p><strong>Prelevati:</strong> {{ currency(w.amount) }}</p>
    <p><strong>Spesi in operazioni collegate:</strong> {{ currency(spent) }}</p>
    <p><strong>Rimanenti:</strong> {{ currency(remaining) }}</p>
    <p><strong>Note:</strong><br /><pre>{{ w.note }}</pre></p>
    <h2>Operazioni collegate</h2>
    <p v-if="!w.operations || w.operations.length === 0">Nessuna operazione collegata a questo prelievo.</p>
    <div v-else class="table-responsive">
      <table class="table table-striped table-hover">
        <thead><tr><th>Data</th><th>Segno</th><th>Importo</th><th>Note</th><th></th></tr></thead>
        <tbody>
          <tr v-for="op in w.operations" :key="op.id">
            <td>{{ op.date }}</td>
            <td>{{ op.sign }}</td>
            <td>{{ currency(op.amount) }}</td>
            <td>{{ op.note }}</td>
            <td><router-link :to="`/operations/${op.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
          </tr>
        </tbody>
      </table>
    </div>
    <router-link :to="`/withdrawals/${w.id}/edit`" class="btn btn-warning">Modifica</router-link>
    <button v-if="!w.archive && (w.complete || remaining <= 0)" class="btn btn-secondary ms-2" @click="archive">Archivia</button>
    <router-link to="/withdrawals" class="btn btn-secondary ms-2">Indietro</router-link>
  </div>
</template>
