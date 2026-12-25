<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { transferService } from '../../services/transferService'
import type { Transfer } from '../../types'
import { currency, formatDate } from '../../utils/format'

const route = useRoute()
const router = useRouter()
const transfer = ref<Transfer | null>(null)

onMounted(async () => {
  transfer.value = await transferService.get(route.params.id as string)
})

const title = computed(() => {
  if (!transfer.value) return ''
  return transfer.value.adjustment
    ? `Aggiustamento numero ${transfer.value.id}`
    : `Trasferimento numero ${transfer.value.id}`
})

const hasRule = computed(() => transfer.value?.repeat !== undefined)

async function destroy() {
  if (!transfer.value) return
  if (!confirm('Sei sicuro?')) return
  await transferService.destroy(transfer.value.id)
  router.push('/transfers')
}
</script>

<template>
  <div v-if="transfer">
    <h1>{{ title }}</h1>
    <ul>
      <li><strong>Data:</strong> {{ transfer.date }}</li>
      <li><strong>Conto in uscita:</strong> {{ transfer.from_account?.name ?? '— (esterno)' }}</li>
      <li><strong>Conto in entrata:</strong> {{ transfer.to_account?.name ?? '— (esterno)' }}</li>
      <li><strong>Importo:</strong> {{ currency(transfer.amount) }}</li>
      <li v-if="transfer.user"><strong>Utente:</strong> {{ transfer.user.name }}</li>
      <li v-if="transfer.type"><strong>Categoria:</strong> {{ transfer.type.name }}</li>
    </ul>
    <p>{{ transfer.note }}</p>

    <p v-if="transfer.source_movement_id" class="mb-2">
      Creato dalla ricorrenza del
      <router-link :to="`/transfers/${transfer.source_movement_id}`">trasferimento n. {{ transfer.source_movement_id }}</router-link>
    </p>

    <div v-if="hasRule" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Ricorrenza</h3>
      </div>
      <div class="card-body">
        <p class="mb-2">{{ transfer.repeat ? 'Ricorrenza attiva' : 'Ricorrenza disattivata' }}</p>
        <div v-if="transfer.realized?.length">
          <strong>Occorrenze create dalla ricorrenza:</strong>
          <router-link
            v-for="r in transfer.realized"
            :key="r.id"
            :to="`/transfers/${r.id}`"
            class="badge text-bg-success me-1 text-decoration-none"
          >{{ formatDate(r.date) }}</router-link>
        </div>
        <div v-if="transfer.suppressed?.length" class="mt-2">
          <strong>Date rimosse:</strong>
          <span v-for="d in transfer.suppressed" :key="d" class="badge text-bg-light text-decoration-line-through me-1">{{ formatDate(d) }}</span>
        </div>
      </div>
    </div>

    <router-link :to="`/transfers/${transfer.id}/edit`" class="btn btn-warning">✏</router-link>
    <button class="btn btn-danger ms-2" @click="destroy">🗑</button>
    <router-link
      v-if="!transfer.adjustment"
      :to="{ path: '/transfers/new', query: { from: transfer.from_account_id ?? undefined, to: transfer.to_account_id ?? undefined, type_id: transfer.type_id ?? undefined, amount: transfer.amount } }"
      class="btn btn-info ms-2"
      title="Aggiungi trasferimento simile"
    >+</router-link>
  </div>
</template>
