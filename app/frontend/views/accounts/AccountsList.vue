<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { accountService } from '../../services/accountService'
import { bankLogoPath, accountIcon, cashBadge } from '../../utils/bankLogo'
import type { Account } from '../../types'

const accounts = ref<Account[]>([])
const brokenLogos = ref<Set<string>>(new Set())

function logoFor(account: Account): string | null {
  const logo = bankLogoPath(account.name)
  return logo && !brokenLogos.value.has(logo) ? logo : null
}

function onLogoError(account: Account) {
  const logo = bankLogoPath(account.name)
  if (logo) brokenLogos.value.add(logo)
}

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
          <th>IBAN</th>
          <th colspan="2"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="account in accounts" :key="account.id">
          <td>
            <img v-if="logoFor(account)" :src="logoFor(account)" class="account-logo" :alt="account.name" @error="onLogoError(account)" />
            <i v-else :class="['bi', accountIcon(account.cash)]" aria-hidden="true"></i>
            {{ account.name }}
            <span v-if="cashBadge(account.cash)" class="badge ms-1" :class="cashBadge(account.cash)!.class">{{ cashBadge(account.cash)!.label }}</span>
          </td>
          <td>{{ account.iban ?? '' }}</td>
          <td><router-link :to="`/accounts/${account.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button type="button" class="btn btn-sm btn-danger" @click="destroy(account.id)">🗑</button></td>
        </tr>
      </tbody>
    </table>
    </div>
    <router-link to="/accounts/new" class="btn btn-primary">Nuovo conto</router-link>
  </div>
</template>

<style scoped>
.account-logo {
  height: 1.25rem;
  width: auto;
  margin-right: 0.35rem;
  vertical-align: middle;
}
</style>
