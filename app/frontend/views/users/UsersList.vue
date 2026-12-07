<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { userService } from '../../services/userService'
import PaginationBar from '../../components/PaginationBar.vue'
import type { User } from '../../types'

const users = ref<User[]>([])
const page = ref(1)
const perPage = 30
const total = ref(0)
const totalPages = computed(() => Math.max(1, Math.ceil(total.value / perPage)))

async function load() {
  const res = await userService.getPage(page.value)
  users.value = res.items
  total.value = res.total
  page.value = res.page
}

onMounted(load)

async function goTo(p: number) {
  if (p < 1 || p > totalPages.value || p === page.value) return
  page.value = p
  await load()
}
</script>

<template>
  <div>
    <h1>Utenti</h1>
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead><tr><th>Nome</th><th>Email</th><th colspan="2"></th></tr></thead>
      <tbody>
        <tr v-for="u in users" :key="u.id">
          <td>{{ u.name }}</td>
          <td>{{ u.email }}</td>
          <td><router-link :to="`/users/${u.id}`" class="btn btn-sm btn-primary">&#9432;</router-link></td>
          <td><router-link :to="`/users/${u.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
        </tr>
      </tbody>
    </table>
    </div>
    <PaginationBar class="mt-2" :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <router-link to="/users/new" class="btn btn-primary">Nuovo utente</router-link>
  </div>
</template>
