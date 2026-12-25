<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { operationService } from '../services/operationService'
import { transferService } from '../services/transferService'
import type { Operation, Transfer } from '../types'
import { currency, formatDate } from '../utils/format'

const props = defineProps<{ kind: 'operation' | 'transfer' }>()

const route = useRoute()
const router = useRouter()
const movement = ref<Operation | Transfer | null>(null)

const basePath = computed(() => (props.kind === 'operation' ? '/operations' : '/transfers'))

onMounted(async () => {
  const id = route.params.id as string
  const data = props.kind === 'operation' ? await operationService.get(id) : await transferService.get(id)
  data.date = `${data.year}-${String(data.month).padStart(2, '0')}-${String(data.day).padStart(2, '0')}`
  movement.value = data
})

const title = computed(() => {
  if (!movement.value) return ''
  if (props.kind === 'operation') return `Operazione numero ${movement.value.id}`
  return movement.value.adjustment ? `Aggiustamento numero ${movement.value.id}` : `Trasferimento numero ${movement.value.id}`
})

const noun = computed(() => {
  if (props.kind === 'operation') return 'operazione'
  return movement.value?.adjustment ? 'aggiustamento' : 'trasferimento'
})

const similarTo = computed(() => {
  const m = movement.value
  if (!m) return null
  if (props.kind === 'operation') {
    const op = m as Operation
    return { path: '/operations/new', query: { type_id: op.type_id, sign: op.sign, user_id: op.user_id, amount: op.amount, note: op.note } }
  }
  const t = m as Transfer
  if (t.adjustment) return null
  return { path: '/transfers/new', query: { from: t.from_account_id ?? undefined, to: t.to_account_id ?? undefined, type_id: t.type_id ?? undefined, amount: t.amount } }
})

async function destroy() {
  if (!movement.value) return
  if (!confirm('Sei sicuro?')) return
  const { year, month } = movement.value
  if (props.kind === 'operation') {
    await operationService.destroy(movement.value.id)
    router.push(`/operations/${year}/${String(month).padStart(2, '0')}`)
  } else {
    await transferService.destroy(movement.value.id)
    router.push('/transfers')
  }
}
</script>

<template>
  <div v-if="movement">
    <h1>{{ title }}</h1>
    <ul>
      <li><strong>Data:</strong> {{ movement.date }}</li>
      <li v-if="movement.type"><strong>Tipo:</strong> {{ movement.type.name }}</li>
      <li v-if="movement.user"><strong>Utente:</strong> {{ movement.user.name }}</li>
      <li><strong>Conto in uscita:</strong> {{ movement.from_account?.name ?? '— (esterno)' }}</li>
      <li><strong>Conto in entrata:</strong> {{ movement.to_account?.name ?? '— (esterno)' }}</li>
      <li><strong>Importo:</strong> {{ movement.sign ? `${movement.sign} ` : '' }}{{ currency(movement.amount) }}</li>
    </ul>
    <p>{{ movement.note }}</p>

    <div v-if="movement.recurrence" class="card mb-3">
      <div class="card-header">
        <h3 class="card-title mb-0 fs-6">Ricorrenza</h3>
      </div>
      <div class="card-body">
        <p v-if="movement.recurrence.master_id !== movement.id" class="mb-2">
          Creato dalla ricorrenza:
          <router-link :to="`${basePath}/${movement.recurrence.master_id}`" class="badge text-bg-success me-1 text-decoration-none">{{ noun }} n. {{ movement.recurrence.master_id }}{{ movement.recurrence.master_date ? ` del ${formatDate(movement.recurrence.master_date)}` : '' }}</router-link>
        </p>
        <div v-if="movement.recurrence.siblings.length">
          <strong>Occorrenze create dalla ricorrenza:</strong>
          <router-link
            v-for="s in movement.recurrence.siblings"
            :key="s.id"
            :to="`${basePath}/${s.id}`"
            class="badge text-bg-success me-1 text-decoration-none"
          >{{ formatDate(s.date) }}</router-link>
        </div>
        <div v-if="movement.recurrence.planned.length" class="mt-2">
          <strong>Prossime occorrenze previste:</strong>
          <span v-for="p in movement.recurrence.planned" :key="p.date" class="badge text-bg-secondary me-1">{{ formatDate(p.date) }}</span>
        </div>
        <div v-if="movement.recurrence.suppressed?.length" class="mt-2">
          <strong>Date rimosse:</strong>
          <span v-for="d in movement.recurrence.suppressed" :key="d" class="badge text-bg-light text-decoration-line-through me-1">{{ formatDate(d) }}</span>
        </div>
      </div>
    </div>

    <router-link :to="`${basePath}/${movement.id}/edit`" class="btn btn-warning">✏</router-link>
    <button class="btn btn-danger ms-2" @click="destroy">🗑</button>
    <router-link v-if="similarTo" :to="similarTo" class="btn btn-info ms-2" title="Aggiungi movimento simile">+</router-link>
  </div>
</template>
