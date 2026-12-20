<script setup lang="ts">
import { ref, computed, onMounted, watch } from 'vue'
import { accountService } from '../../services/accountService'
import { bankLogoPath, accountIcon } from '../../utils/bankLogo'
import PaginationBar from '../../components/PaginationBar.vue'
import DoughnutChart from '../../components/charts/DoughnutChart.vue'
import { usePagedList } from '../../composables/usePagedList'
import { currency, formatDate, activityStale, kindLabel } from '../../utils/format'
import { accountsPieData } from '../../utils/accountPie'
import { ACCOUNT_KINDS } from '../../types'
import type { Account, AccountSummary } from '../../types'

const { items: accounts, page, total, totalPages, load, goTo } = usePagedList(accountService.getPage)
const brokenLogos = ref<Set<string>>(new Set())
const summary = ref<AccountSummary | null>(null)
const selected = ref<Set<number>>(new Set())
const filteredSummary = ref<AccountSummary | null>(null)

const pieData = computed(() => (summary.value ? accountsPieData(summary.value.accounts) : null))
const totalsSummary = computed(() => (selected.value.size > 0 ? filteredSummary.value : summary.value))

watch(selected, async (sel) => {
  if (sel.size === 0) {
    filteredSummary.value = null
    return
  }
  filteredSummary.value = await accountService.summary({ account_ids: [...sel] }).catch(() => null)
})

function toggleSelection(id: number) {
  const next = new Set(selected.value)
  if (next.has(id)) next.delete(id)
  else next.add(id)
  selected.value = next
}

onMounted(async () => {
  await load()
  accountService.summary().then((s) => (summary.value = s)).catch(() => (summary.value = null))
})

function logoFor(account: Account): string | undefined {
  const logo = bankLogoPath(account.name)
  return logo && !brokenLogos.value.has(logo) ? logo : undefined
}

function onLogoError(account: Account) {
  const logo = bankLogoPath(account.name)
  if (logo) brokenLogos.value.add(logo)
}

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
    <div v-if="pieData && pieData.labels.length" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Distribuzione dei saldi sui conti</h3>
      </div>
      <div class="card-body accounts-pie">
        <DoughnutChart :data="pieData" />
      </div>
    </div>
    <div v-if="totalsSummary" class="card mb-3" data-testid="accounts-totals">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">
          Totali dei conti
          <span v-if="selected.size" class="badge text-bg-secondary">{{ selected.size }}</span>
        </h3>
      </div>
      <div class="card-body">
        <div class="row g-2">
          <div class="col-6 col-md-4 col-lg-3">
            <div class="border rounded p-2 h-100 bg-light">
              <div><strong>Totale</strong></div>
              <div class="fs-5">{{ currency(totalsSummary.total_balance) }}</div>
            </div>
          </div>
          <div v-for="kind in ACCOUNT_KINDS" :key="kind" class="col-6 col-md-4 col-lg-3">
            <div class="border rounded p-2 h-100 bg-light">
              <div><strong>{{ kindLabel(kind) }}</strong></div>
              <div class="fs-5">{{ currency(totalsSummary.totals_by_kind[kind]) }}</div>
            </div>
          </div>
        </div>
      </div>
    </div>
    <PaginationBar :page="page" :total-pages="totalPages" :total="total" @go-to="goTo" />
    <div class="table-responsive">
    <table class="table table-striped table-hover">
      <thead>
        <tr>
          <th class="col-select"></th>
          <th class="col-icon"></th>
          <th>Nome</th>
          <th>Tipo</th>
          <th>IBAN</th>
          <th>Appartiene a</th>
          <th>Saldo iniziale</th>
          <th>Saldo</th>
          <th colspan="2"></th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="account in accounts" :key="account.id">
          <td class="col-select">
            <input
              type="checkbox"
              class="form-check-input"
              :data-testid="`select-account-${account.id}`"
              :checked="selected.has(account.id)"
              :aria-label="`Seleziona ${account.name}`"
              @change="toggleSelection(account.id)"
            />
          </td>
          <td class="col-icon">
            <span class="account-badge">
              <img v-if="logoFor(account)" :src="logoFor(account)" class="account-logo" :alt="account.name" @error="onLogoError(account)" />
              <i v-else :class="['bi', accountIcon(account.kind === 'cash')]" aria-hidden="true"></i>
            </span>
          </td>
          <td>
            <router-link :to="`/accounts/${account.id}`">{{ account.name }}</router-link>
            <div v-if="account.description" class="text-muted small">{{ account.description }}</div>
            <div v-if="account.kind === 'investment'" class="small">
              Ultimo aggiornamento:
              {{ account.last_activity_at ? formatDate(account.last_activity_at) : 'mai' }}
              <span
                v-if="activityStale(account.last_activity_at)"
                class="badge text-bg-warning ms-1"
                title="L'ultimo movimento sul conto risale a più di 30 giorni fa: aggiorna il valore"
              >da aggiornare</span>
            </div>
          </td>
          <td>
            <span v-if="account.kind === 'cash'" class="badge bg-info">{{ kindLabel(account.kind) }}</span>
            <span v-else-if="account.kind === 'investment'" class="badge text-bg-secondary">{{ kindLabel(account.kind) }}</span>
            <span v-else class="badge bg-secondary">{{ kindLabel(account.kind) }}</span>
          </td>
          <td>{{ account.iban ?? '' }}</td>
          <td>{{ account.user?.name ?? 'Nessuno' }}</td>
          <td>
            {{ currency(account.opening_balance) }}
            <span class="text-muted small">({{ account.opening_date }})</span>
          </td>
          <td>
            {{ currency(account.balance ?? 0) }}
            <span v-if="account.allow_negative" class="badge text-bg-warning ms-1">consente negativo</span>
          </td>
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
.col-select {
  width: 2.5rem;
}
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
.accounts-pie {
  max-width: 32rem;
  margin: 0 auto;
}
</style>
