<script setup lang="ts">
import { ref, computed, watch, onMounted } from 'vue'
import { useOperationsStore } from '../../stores/operations'
import { operationService } from '../../services/operationService'
import PaginationBar from '../../components/PaginationBar.vue'
import type { Operation } from '../../types'

const store = useOperationsStore()
const localOps = ref<Operation[]>([])
const key = ref('')
const page = ref(1)
const perPage = 30
const total = ref(0)

const totalPages = computed(() => Math.max(1, Math.ceil(total.value / perPage)))

async function load() {
  const res = await operationService.getList(key.value || undefined, page.value)
  localOps.value = res.operations
  total.value = res.total
  page.value = res.page
}

onMounted(load)

watch(
  () => store.version,
  () => {
    load()
  },
)

async function search() {
  page.value = 1
  await load()
}

async function goTo(p: number) {
  if (p < 1 || p > totalPages.value || p === page.value) return
  page.value = p
  await load()
}

async function destroy(id: number) {
  if (!confirm('Sei sicuro?')) return
  await operationService.destroy(id)
  await load()
}

const sorted = computed(() =>
  [...localOps.value].sort((a, b) => b.date.localeCompare(a.date)),
)
</script>

<template>
  <div>
    <h1>Ricerca</h1>
    <div class="d-flex gap-2 mb-3">
      <input v-model="key" type="search" class="form-control" placeholder="Ricerca" @keyup.enter="search" />
      <button class="btn btn-info" @click="search">Cerca</button>
    </div>
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr>
          <th>Data</th><th>Tipo</th><th>Utente</th><th>Conto</th><th>Importo</th><th>Note</th><th colspan="3"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="op in sorted" :key="op.id">
          <td>{{ op.date }}</td>
          <td>{{ op.type.name }}</td>
          <td>{{ op.user.name }}</td>
          <td>{{ op.account?.name ?? '' }}</td>
          <td>{{ op.sign === '-' ? -op.amount : op.amount }} €</td>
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
