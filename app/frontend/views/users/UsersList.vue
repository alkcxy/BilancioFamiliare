<script setup lang="ts">
import { onMounted } from 'vue'
import { userService } from '../../services/userService'
import PaginationBar from '../../components/PaginationBar.vue'
import { usePagedList } from '../../composables/usePagedList'
import type { User } from '../../types'

const { items: users, page, total, totalPages, load, goTo } = usePagedList(userService.getPage)

onMounted(load)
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
