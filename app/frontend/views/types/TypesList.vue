<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { typeService } from '../../services/typeService'
import { currency } from '../../utils/format'
import PaginationBar from '../../components/PaginationBar.vue'
import type { Type } from '../../types'

const types = ref<Type[]>([])
const page = ref(1)
const perPage = 30
const total = ref(0)
const totalPages = computed(() => Math.max(1, Math.ceil(total.value / perPage)))

async function load() {
  const res = await typeService.getPage(page.value)
  types.value = res.items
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
  if (!confirm('Eliminare questa categoria?')) return
  await typeService.destroy(id)
  await load()
}
</script>

<template>
  <div>
    <h1>Categorie</h1>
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
