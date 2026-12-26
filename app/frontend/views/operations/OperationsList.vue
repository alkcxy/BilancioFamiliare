<script setup lang="ts">
import { ref, watch, onMounted } from 'vue'
import { useOperationsStore } from '../../stores/operations'
import { operationService } from '../../services/operationService'
import PaginationBar from '../../components/PaginationBar.vue'
import { usePagedList } from '../../composables/usePagedList'
import { useLiveSearch, LIVE_SEARCH_MIN_CHARS } from '../../composables/useLiveSearch'
import { currency } from '../../utils/format'

const store = useOperationsStore()
const key = ref('')
const { items: localOps, page, total, totalPages, load, goTo } = usePagedList((p) =>
  operationService.getList(key.value.length >= LIVE_SEARCH_MIN_CHARS ? key.value : undefined, p),
)

useLiveSearch(key, () => {
  page.value = 1
  load()
})

onMounted(load)

watch(
  () => store.version,
  () => {
    load()
  },
)

async function destroy(id: number) {
  if (!confirm('Sei sicuro?')) return
  await operationService.destroy(id)
  await load()
}

// the server already orders by date DESC; no client-side re-sort of the page
</script>

<template>
  <div>
    <h1>Ricerca</h1>
    <input v-model="key" type="search" class="form-control mb-3" placeholder="Ricerca" />
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr>
          <th>Data</th><th>Tipo</th><th>Utente</th><th>Conto</th><th>Importo</th><th>Note</th><th colspan="3"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="op in localOps" :key="op.id">
          <td>{{ op.date }}</td>
          <td>{{ op.type.name }}</td>
          <td>{{ op.user.name }}</td>
          <td>{{ op.account?.name ?? '' }}</td>
          <td>{{ currency(op.sign === '-' ? -op.amount : op.amount) }}</td>
          <td>{{ op.note }}</td>
          <td><router-link :to="`/operations/${op.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
          <td><router-link :to="`/operations/${op.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button class="btn btn-sm btn-danger" @click="destroy(op.id)">🗑</button></td>
        </tr>
      </tbody>
    </table>
    </div>
    <PaginationBar class="mt-2" :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <router-link to="/operations/new" class="btn btn-primary">Nuova operazione</router-link>
  </div>
</template>
