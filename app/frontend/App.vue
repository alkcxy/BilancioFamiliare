<script setup lang="ts">
import { ref, watch, onMounted, computed } from 'vue'
import { useRoute } from 'vue-router'
import { useAuthStore } from './stores/auth'
import { useOperationsStore } from './stores/operations'
import { operationService } from './services/operationService'
import { connectCable, disconnectCable } from './lib/cable'
import { MONTHS } from './utils/months'
import { navSelection } from './utils/navSelection'
import FrequentOperationsFab from './components/FrequentOperationsFab.vue'

const route = useRoute()
const auth = useAuthStore()
const opsStore = useOperationsStore()
const openMenu = ref<string | null>(null)
const navOpen = ref(false)

const years = computed(() =>
  [...opsStore.maxByYear].map((e) => e.year).sort((a, b) => b - a),
)
const currentYear = new Date().getFullYear()
const months = MONTHS

const selection = computed(() => navSelection(route.params))
const yearLabel = computed(() => selection.value.year ?? 'Anno')
const monthLabel = computed(
  () => MONTHS.find((m) => m.id === selection.value.month)?.name ?? 'Mese',
)
const monthsYear = computed(() => selection.value.year ?? currentYear)

function toggle(menu: string) {
  openMenu.value = openMenu.value === menu ? null : menu
}

function close() {
  openMenu.value = null
  navOpen.value = false
}

onMounted(async () => {
  if (auth.isAuthenticated) {
    connectCable()
    await operationService.getMax()
  }
})

watch(
  () => auth.isAuthenticated,
  async (authenticated) => {
    if (authenticated) {
      connectCable()
      await operationService.getMax()
    } else {
      disconnectCable()
    }
  },
)
</script>

<template>
  <nav v-if="auth.isAuthenticated" class="navbar navbar-expand-lg navbar-light bg-light mb-3 sticky-top">
    <div class="container">
      <router-link to="/" class="navbar-brand" @click="close">Bilancio</router-link>

      <button class="navbar-toggler ms-auto" type="button" @click.stop="navOpen = !navOpen; openMenu = null">
        <span class="navbar-toggler-icon"></span>
      </button>

      <div class="collapse navbar-collapse" :class="{ show: navOpen }">
        <div class="navbar-nav me-auto">

          <!-- Utenti -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'users' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('users')">Utenti</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'users' }">
              <router-link to="/users" class="dropdown-item" @click="close">Lista</router-link>
              <router-link to="/users/new" class="dropdown-item" @click="close">Nuovo utente</router-link>
            </div>
          </div>

          <!-- Operazioni -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'ops' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('ops')">Operazioni</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'ops' }">
              <router-link to="/operations" class="dropdown-item" @click="close">Lista</router-link>
              <router-link to="/operations/new" class="dropdown-item" @click="close">Nuova operazione</router-link>
              <router-link to="/operations/import" class="dropdown-item" @click="close">Importa da estratto conto</router-link>
            </div>
          </div>

          <!-- Previsione -->
          <div class="nav-item">
            <router-link to="/forecast" class="nav-link" @click="close">Previsione</router-link>
          </div>

          <!-- Categorie -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'types' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('types')">Categorie</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'types' }">
              <router-link to="/types" class="dropdown-item" @click="close">Lista</router-link>
              <router-link to="/types/new" class="dropdown-item" @click="close">Nuova categoria</router-link>
            </div>
          </div>

          <!-- Conti -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'accounts' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('accounts')">Conti</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'accounts' }">
              <router-link to="/accounts" class="dropdown-item" @click="close">Lista</router-link>
              <router-link to="/accounts/new" class="dropdown-item" @click="close">Nuovo conto</router-link>
              <div class="dropdown-divider"></div>
              <router-link to="/transfers" class="dropdown-item" @click="close">Trasferimenti</router-link>
              <router-link to="/transfers/new" class="dropdown-item" @click="close">Nuovo trasferimento</router-link>
            </div>
          </div>

          <!-- Prelievi -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'withdrawals' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('withdrawals')">Prelievi</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'withdrawals' }">
              <router-link to="/withdrawals" class="dropdown-item" @click="close">Lista</router-link>
              <router-link to="/withdrawals/all" class="dropdown-item" @click="close">Tutti</router-link>
              <router-link to="/withdrawals/archive" class="dropdown-item" @click="close">Archivio</router-link>
              <div class="dropdown-divider"></div>
              <router-link to="/withdrawals/new" class="dropdown-item" @click="close">Nuovo prelievo</router-link>
            </div>
          </div>

          <!-- Anno -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'year' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('year')">{{ yearLabel }}</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'year' }">
              <router-link
                v-for="y in years"
                :key="y"
                :to="`/operations/year/${y}`"
                class="dropdown-item"
                @click="close"
              >{{ y }}</router-link>
            </div>
          </div>

          <!-- Mese -->
          <div class="nav-item dropdown" :class="{ show: openMenu === 'month' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('month')">{{ monthLabel }}</a>
            <div class="dropdown-menu" :class="{ show: openMenu === 'month' }">
              <router-link
                v-for="m in months"
                :key="m.id"
                :to="`/operations/${monthsYear}/${m.id}`"
                class="dropdown-item"
                @click="close"
              >{{ m.name }}</router-link>
            </div>
          </div>

        </div>

        <div class="navbar-nav">
          <div class="nav-item dropdown" :class="{ show: openMenu === 'profile' }">
            <a class="nav-link dropdown-toggle" href="#" @click.prevent="toggle('profile')">{{ auth.currentUser?.name }}</a>
            <div class="dropdown-menu dropdown-menu-end" :class="{ show: openMenu === 'profile' }">
              <router-link v-if="auth.currentUser" :to="`/users/${auth.currentUser.id}/edit`" class="dropdown-item" @click="close">Le mie info</router-link>
              <router-link v-if="auth.currentUser" to="/api-tokens" class="dropdown-item" @click="close">Token API</router-link>
              <div class="dropdown-divider"></div>
              <router-link to="/logout" class="dropdown-item text-danger" @click="close">Esci</router-link>
            </div>
          </div>
        </div>
      </div>
    </div>
  </nav>

  <div class="container" @click.self="close">
    <router-view :key="route.fullPath" @click="close" />

    <FrequentOperationsFab
      v-if="auth.isAuthenticated && route.name !== 'operations-new'"
      @click="close"
    />
  </div>
</template>
