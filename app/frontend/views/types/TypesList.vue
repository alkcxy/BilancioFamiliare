<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { typeService } from '../../services/typeService'
import { currency } from '../../utils/format'
import PaginationBar from '../../components/PaginationBar.vue'
import { usePagedList } from '../../composables/usePagedList'
import { useLiveSearch, LIVE_SEARCH_MIN_CHARS } from '../../composables/useLiveSearch'

const key = ref('')
const { items: types, page, total, totalPages, load, goTo } = usePagedList((p) =>
  typeService.getPage(p, key.value.length >= LIVE_SEARCH_MIN_CHARS ? key.value : undefined),
)

useLiveSearch(key, () => {
  page.value = 1
  load()
})

onMounted(load)

async function destroy(id: number) {
  if (!confirm('Eliminare questa categoria?')) return
  await typeService.destroy(id)
  await load()
}
</script>

<template>
  <div>
    <h1>Categorie</h1>
    <input v-model="key" type="search" class="form-control mb-3" placeholder="Ricerca" />
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr>
          <th>Nome</th>
          <th>Descrizione</th>
          <th>Tipo padre</th>
          <th>Tetto Spesa Mens.</th>
          <th colspan="3"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="type in types" :key="type.id" :class="{ 'table-secondary text-muted': type.disabled === true }">
          <td>
            {{ type.name }}
            <span v-if="type.disabled === true" class="badge bg-secondary ms-1">disabilitata</span>
          </td>
          <td>{{ type.description }}</td>
          <td>{{ type.master_type?.id !== type.id ? type.master_type?.name : '' }}</td>
          <td>
            {{ currency(type.spending_roof) }}
            <div v-for="(limit, key) in type.spending_limit" :key="key">
              {{ limit.month }} - {{ currency(limit.amount) }}
            </div>
          </td>
          <td><router-link :to="`/types/${type.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
          <td><router-link :to="`/types/${type.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button type="button" class="btn btn-sm btn-danger" @click="destroy(type.id)">🗑</button></td>
        </tr>
      </tbody>
    </table>
    <PaginationBar class="mt-2" :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    </div>
    <router-link to="/types/new" class="btn btn-primary">Nuova categoria</router-link>
  </div>
</template>
