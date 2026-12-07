<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { withdrawalService } from '../../services/withdrawalService'
import { currency } from '../../utils/format'
import { accountBadge } from '../../utils/bankLogo'
import PaginationBar from '../../components/PaginationBar.vue'
import type { Withdrawal } from '../../types'

const withdrawals = ref<Withdrawal[]>([])
const page = ref(1)
const perPage = 30
const total = ref(0)
const totalPages = computed(() => Math.max(1, Math.ceil(total.value / perPage)))

async function load() {
  const res = await withdrawalService.getArchive(page.value)
  withdrawals.value = res.withdrawals
  total.value = res.total
  page.value = res.page
}

onMounted(load)

async function goTo(p: number) {
  if (p < 1 || p > totalPages.value || p === page.value) return
  page.value = p
  await load()
}

async function destroy(id: number) {
  if (!confirm('Eliminare questo prelievo?')) return
  await withdrawalService.destroy(id)
  await load()
}
</script>

<template>
  <div>
    <h1>Prelievi Archiviati</h1>
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr><th>Data</th><th>Note</th><th>Utente</th><th>Conto</th><th>Importo</th><th>Stato</th><th colspan="3"></th></tr>
      </thead>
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
          <td><span class="badge bg-secondary">archiviato</span></td>
          <td><router-link :to="`/withdrawals/${w.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
          <td><router-link :to="`/withdrawals/${w.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button class="btn btn-sm btn-danger" @click="destroy(w.id)">🗑</button></td>
        </tr>
      </tbody>
    </table>
    </div>
    <PaginationBar class="mt-2" :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <router-link to="/withdrawals" class="d-block mb-1">Mostra solo i prelievi non spesi</router-link>
    <router-link to="/withdrawals/all" class="d-block mb-1">Mostra tutti i prelievi non archiviati</router-link>
    <router-link to="/withdrawals/new" class="btn btn-primary mt-2">Nuovo Prelievo</router-link>
  </div>
</template>
