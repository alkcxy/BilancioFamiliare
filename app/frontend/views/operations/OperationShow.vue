<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { operationService } from '../../services/operationService'
import type { Operation } from '../../types'
import { currency, formatDate } from '../../utils/format'

const route = useRoute()
const router = useRouter()
const op = ref<Operation | null>(null)

onMounted(async () => {
  const data = await operationService.get(route.params.id as string)
  data.date = `${data.year}-${String(data.month).padStart(2, '0')}-${String(data.day).padStart(2, '0')}`
  op.value = data
})

async function destroy() {
  if (!confirm('Sei sicuro?')) return
  const { year, month } = op.value!
  await operationService.destroy(op.value!.id)
  router.push(`/operations/${year}/${String(month).padStart(2, '0')}`)
}
</script>

<template>
  <div v-if="op">
    <h1>Operazione numero {{ op.id }}</h1>
    <ul>
      <li><strong>Data:</strong> {{ op.date }}</li>
      <li><strong>Tipo:</strong> {{ op.type.name }}</li>
      <li><strong>Utente:</strong> {{ op.user.name }}</li>
      <li v-if="op.account"><strong>Conto:</strong> {{ op.account.name }}</li>
      <li><strong>Importo:</strong> {{ op.sign }} {{ currency(op.amount) }}</li>
      <li v-if="op.withdrawals && op.withdrawals.length">
        <strong>Prelievi:</strong>
        <router-link v-for="w in op.withdrawals" :key="w.id" :to="`/withdrawals/${w.id}`" class="me-2">
          n. {{ w.id }} del {{ w.date }} ({{ currency(w.amount) }})
        </router-link>
      </li>
    </ul>
    <p>{{ op.note }}</p>

    <div v-if="op.recurrence" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Ricorrenza</h3>
      </div>
      <div class="card-body">
        <p v-if="op.recurrence.master_id !== op.id" class="mb-2">
          Creata dalla ricorrenza della
          <router-link :to="`/operations/${op.recurrence.master_id}`">operazione n. {{ op.recurrence.master_id }}{{ op.recurrence.master_date ? ` del ${formatDate(op.recurrence.master_date)}` : '' }}</router-link>
        </p>
        <div v-if="op.recurrence.siblings.length">
          <strong>Altre operazioni create dalla ricorrenza:</strong>
          <router-link
            v-for="s in op.recurrence.siblings"
            :key="s.id"
            :to="`/operations/${s.id}`"
            class="badge text-bg-success me-1 text-decoration-none"
          >{{ formatDate(s.date) }}</router-link>
        </div>
        <div v-if="op.recurrence.planned.length" class="mt-2">
          <strong>Prossime occorrenze previste:</strong>
          <span v-for="p in op.recurrence.planned" :key="p.date" class="badge text-bg-secondary me-1">{{ formatDate(p.date) }}</span>
        </div>
        <div v-if="op.recurrence.suppressed?.length" class="mt-2">
          <strong>Date rimosse:</strong>
          <span v-for="d in op.recurrence.suppressed" :key="d" class="badge text-bg-light text-decoration-line-through me-1">{{ formatDate(d) }}</span>
        </div>
      </div>
    </div>

    <router-link :to="`/operations/${op.id}/edit`" class="btn btn-warning">✏</router-link>
    <button class="btn btn-danger ms-2" @click="destroy">🗑</button>
    <router-link
      :to="{ path: '/operations/new', query: { type_id: op.type_id, sign: op.sign, user_id: op.user_id, amount: op.amount, note: op.note } }"
      class="btn btn-info ms-2"
      :title="`Aggiungi operazione di tipo ${op.type.name}`"
    >+</router-link>
  </div>
</template>
