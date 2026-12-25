<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute } from 'vue-router'
import { accountService } from '../../services/accountService'
import { currency } from '../../utils/format'
import type { Account, AccountMovement } from '../../types'

const route = useRoute()
const account = ref<Account | null>(null)
const movements = ref<AccountMovement[]>([])

const balance = computed(() => account.value?.balance ?? 0)

onMounted(async () => {
  const [acc, movs] = await Promise.all([
    accountService.get(route.params.id as string),
    accountService.movements(route.params.id as string),
  ])
  account.value = acc
  movements.value = movs
})
</script>

<template>
  <div v-if="account">
    <h1>{{ account.name }}</h1>
    <p class="text-muted">
      Saldo attuale: <strong>{{ currency(balance) }}</strong>
      <span v-if="account.kind !== 'bank'" class="badge ms-1" :class="account.kind === 'cash' ? 'text-bg-warning' : 'text-bg-secondary'">{{ account.kind === 'cash' ? 'Contanti' : 'Investimento' }}</span>
    </p>
    <div class="table-responsive">
      <table class="table table-striped table-hover">
        <thead>
          <tr><th>Data</th><th>Tipo</th><th>Importo</th><th>Note</th></tr>
        </thead>
        <tbody>
          <tr v-for="m in movements" :key="`${m.kind}-${m.id}`">
            <td>{{ m.date }}</td>
            <td>
              <router-link v-if="m.kind === 'operation'" :to="`/operations/${m.id}`">{{ m.type_name ?? 'Operazione' }}</router-link>
              <router-link v-else-if="m.kind === 'transfer'" :to="`/transfers/${m.id}`">Trasferimento</router-link>
              <router-link v-else :to="`/transfers/${m.id}`">Aggiustamento</router-link>
            </td>
            <td :class="m.sign === '+' ? 'text-success' : 'text-danger'">{{ m.sign }}{{ currency(Math.abs(m.amount)) }}</td>
            <td>{{ m.note }}</td>
          </tr>
        </tbody>
      </table>
    </div>
    <router-link to="/accounts" class="btn btn-secondary">Indietro</router-link>
    <router-link :to="`/transfers/new?from=${account.id}`" class="btn btn-primary ms-2">Trasferisci da questo conto</router-link>
    <router-link :to="`/transfers/new?to=${account.id}`" class="btn btn-outline-primary ms-2">Ricevi su questo conto</router-link>
  </div>
</template>
