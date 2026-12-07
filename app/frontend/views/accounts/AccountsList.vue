<script setup lang="ts">
import { ref, computed, onMounted } from 'vue'
import { accountService } from '../../services/accountService'
import { bankLogoPath, accountIcon, accountBadge } from '../../utils/bankLogo'
import PaginationBar from '../../components/PaginationBar.vue'
import type { Account } from '../../types'

const accounts = ref<Account[]>([])
const brokenLogos = ref<Set<string>>(new Set())
const page = ref(1)
const perPage = 30
const total = ref(0)
const totalPages = computed(() => Math.max(1, Math.ceil(total.value / perPage)))

async function load() {
  const res = await accountService.getPage(page.value)
  accounts.value = res.items
  total.value = res.total
  page.value = res.page
}

async function goTo(p: number) {
  if (p < 1 || p > totalPages.value || p === page.value) return
  page.value = p
  await load()
}

function logoFor(account: Account): string | null {
  const logo = bankLogoPath(account.name)
  return logo && !brokenLogos.value.has(logo) ? logo : null
}

function onLogoError(account: Account) {
  const logo = bankLogoPath(account.name)
  if (logo) brokenLogos.value.add(logo)
}

onMounted(load)

async function destroy(id: number) {
  if (!confirm('Eliminare questo conto? Le operazioni collegate resteranno senza conto.')) return
  await accountService.destroy(id)
  await load()
}
</script>

<template>
  <div>
    <h1>Conti</h1>
    <p class="text-muted">
      Carte, banche e conti usati per i pagamenti (uscite) o per ricevere i soldi (entrate).
    </p>
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr>
          <th class="col-icon"></th>
          <th>Nome</th>
          <th>IBAN</th>
          <th colspan="2"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="account in accounts" :key="account.id">
          <td class="col-icon">
            <span class="account-badge">
              <img v-if="logoFor(account)" :src="logoFor(account)" class="account-logo" :alt="account.name" @error="onLogoError(account)" />
              <i v-else :class="['bi', accountIcon(account.cash)]" aria-hidden="true"></i>
            </span>
          </td>
          <td>
            {{ account.name }}
            <span v-if="accountBadge(account.cash)" class="badge ms-1" :class="accountBadge(account.cash)!.class">{{ accountBadge(account.cash)!.label }}</span>
            <div v-if="account.description" class="text-muted small">{{ account.description }}</div>
          </td>
          <td>{{ account.iban ?? '' }}</td>
          <td><router-link :to="`/accounts/${account.id}/edit`" class="btn btn-sm btn-warning">✏</router-link></td>
          <td><button type="button" class="btn btn-sm btn-danger" @click="destroy(account.id)">🗑</button></td>
        </tr>
      </tbody>
    </table>
    <PaginationBar class="mt-2" :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    </div>
    <router-link to="/accounts/new" class="btn btn-primary">Nuovo conto</router-link>
  </div>
</template>

<style scoped>
.col-icon {
  width: 2.5rem;
}
.account-badge {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 2rem;
  height: 2rem;
  border: 1px solid var(--bs-border-color);
  border-radius: 0.375rem;
  overflow: hidden;
}
.account-logo {
  max-width: 100%;
  max-height: 100%;
  object-fit: contain;
}
</style>
