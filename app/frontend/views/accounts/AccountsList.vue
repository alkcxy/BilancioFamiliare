<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { accountService } from '../../services/accountService'
import type { Account } from '../../types'

const KIND_LABELS: Record<Account['kind'], string> = {
  bank: 'Banca',
  card: 'Carta',
  cash: 'Contanti',
  other: 'Altro',
}

const accounts = ref<Account[]>([])

onMounted(async () => {
  accounts.value = await accountService.getList()
})

async function destroy(id: number) {
  if (!confirm('Eliminare questo conto? Le operazioni collegate resteranno senza conto.')) return
  await accountService.destroy(id)
  accounts.value = accounts.value.filter((a) => a.id !== id)
}
</script>

<template>
  <div>
    <h1>Conti</h1>
    <p class="text-muted">
      Carte, banche e conti usati per i pagamenti (uscite) o per ricevere i soldi (entrate).
    </p>
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr>
          <th>Nome</th>
          <th>Tipo</th>
          <th colspan="2"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="account in accounts" :key="account.id">
          <td>{{ account.name }}</td>
          <td>{{ KIND_LABELS[account.kind] ?? account.kind }}</td>
          <td><router-link :to="`/accounts/${account.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button type="button" class="btn btn-sm btn-danger" @click="destroy(account.id)">🗑</button></td>
        </tr>
      </tbody>
    </table>
    </div>
    <router-link to="/accounts/new" class="btn btn-primary">Nuovo conto</router-link>
  </div>
</template>
