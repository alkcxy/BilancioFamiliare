<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { transferService } from '../../services/transferService'
import { currency } from '../../utils/format'
import PaginationBar from '../../components/PaginationBar.vue'
import { usePagedList } from '../../composables/usePagedList'
import { useLiveSearch, LIVE_SEARCH_MIN_CHARS } from '../../composables/useLiveSearch'

const key = ref('')
const { items: transfers, page, total, totalPages, load, goTo } = usePagedList((p) =>
  transferService.getPage(p, key.value.length >= LIVE_SEARCH_MIN_CHARS ? key.value : undefined),
)

useLiveSearch(key, () => {
  page.value = 1
  load()
})

onMounted(load)

async function destroy(id: number) {
  if (!confirm('Eliminare questo trasferimento?')) return
  await transferService.destroy(id)
  await load()
}
</script>

<template>
  <div>
    <h1>Trasferimenti</h1>
    <p class="text-muted">Giroconti fra i tuoi conti, versamenti/prelievi su broker e aggiustamenti di saldo (non contano né come entrate né come spese).</p>
    <input v-model="key" type="search" class="form-control mb-3" placeholder="Ricerca" />
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
      <table class="table table-striped table-hover">
        <thead>
          <tr>
            <th>Data</th><th>Tipo</th><th>Utente</th><th>Da</th><th>A</th><th>Importo</th><th>Note</th><th colspan="3"></th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="t in transfers" :key="t.id">
            <td>{{ t.date }}</td>
            <td>{{ t.type?.name ?? '' }}</td>
            <td>{{ t.user?.name ?? '' }}</td>
            <td>{{ t.from_account?.name ?? '— (esterno)' }}</td>
            <td>{{ t.to_account?.name ?? '— (esterno)' }}</td>
            <td>{{ currency(t.amount) }}</td>
            <td>{{ t.note }}</td>
            <td><router-link :to="`/transfers/${t.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
            <td><router-link :to="`/transfers/${t.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
            <td><button type="button" class="btn btn-sm btn-danger" @click="destroy(t.id)">🗑</button></td>
          </tr>
        </tbody>
      </table>
      <PaginationBar class="mt-2" :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    </div>
    <router-link to="/transfers/new" class="btn btn-primary">Nuovo trasferimento</router-link>
  </div>
</template>
