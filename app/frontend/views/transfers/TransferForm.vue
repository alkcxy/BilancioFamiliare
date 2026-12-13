<script setup lang="ts">
import { ref, onMounted, computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { transferService } from '../../services/transferService'
import { accountService } from '../../services/accountService'
import type { Account } from '../../types'

const route = useRoute()
const router = useRouter()

const isEdit = computed(() => !!route.params.id)
const accounts = ref<Account[]>([])
const fromId = ref<number | null>(null)
const toId = ref<number | null>(null)
const amount = ref<number | ''>('')
const date = ref(new Date().toISOString().slice(0, 10))
const note = ref('')
const adjustment = ref(false)
const adjustAccountId = ref<number | null>(null)
const adjustDirection = ref<'in' | 'out'>('in')
const submitted = ref(false)
const errors = ref<string[]>([])

onMounted(async () => {
  accounts.value = await accountService.getList()
  if (!isEdit.value) {
    const q = route.query ?? {}
    const fromQ = Number(q.from)
    const toQ = Number(q.to)
    if (Number.isInteger(fromQ) && fromQ > 0 && accounts.value.some(a => a.id === fromQ)) fromId.value = fromQ
    if (Number.isInteger(toQ) && toQ > 0 && accounts.value.some(a => a.id === toQ)) toId.value = toQ
  }
  if (isEdit.value) {
    const t = await transferService.get(route.params.id as string)
    amount.value = t.amount
    date.value = t.date
    note.value = t.note ?? ''
    adjustment.value = t.adjustment
    if (t.adjustment) {
      adjustAccountId.value = (t.to_account_id ?? t.from_account_id) as number | null
      adjustDirection.value = t.to_account_id ? 'in' : 'out'
    } else {
      fromId.value = t.from_account_id
      toId.value = t.to_account_id
    }
  }
})

async function submit() {
  submitted.value = true
  errors.value = []
  if (amount.value === '' || Number(amount.value) <= 0) {
    errors.value.push("L'importo deve essere positivo.")
    return
  }
  if (!note.value.trim()) {
    errors.value.push('La nota è obbligatoria.')
    return
  }
  let payload: { from_account_id: number | null; to_account_id: number | null; amount: number; date: string; note: string }
  if (adjustment.value) {
    if (adjustAccountId.value === null) {
      errors.value.push("Seleziona il conto dell'aggiustamento.")
      return
    }
    payload = adjustDirection.value === 'in'
      ? { from_account_id: null, to_account_id: adjustAccountId.value, amount: Number(amount.value), date: date.value, note: note.value.trim() }
      : { from_account_id: adjustAccountId.value, to_account_id: null, amount: Number(amount.value), date: date.value, note: note.value.trim() }
  } else {
    if (fromId.value === null || toId.value === null) {
      errors.value.push('Seleziona entrambi i conti (o spunta Aggiustamento).')
      return
    }
    if (fromId.value === toId.value) {
      errors.value.push('Origine e destinazione coincidono.')
      return
    }
    payload = { from_account_id: fromId.value, to_account_id: toId.value, amount: Number(amount.value), date: date.value, note: note.value.trim() }
  }

  try {
    if (isEdit.value) {
      await transferService.put(route.params.id as string, payload)
    } else {
      await transferService.post(payload)
    }
    router.push('/transfers')
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore di salvataggio.')
  }
}
</script>

<template>
  <div>
    <h1>{{ isEdit ? 'Modifica trasferimento' : 'Nuovo trasferimento' }}</h1>
    <div v-if="errors.length" class="alert alert-danger">
      <p v-for="e in errors" :key="e" class="mb-0">{{ e }}</p>
    </div>
    <form novalidate @submit.prevent="submit">
      <div v-if="!adjustment" class="row mb-3">
        <label for="transfer-from" class="col-sm-2 col-form-label" :class="{ 'required-star': !adjustment }">Da conto</label>
        <div class="col-sm-10">
          <select id="transfer-from" v-model="fromId" class="form-select">
            <option :value="null">—</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
        </div>
      </div>
      <div v-if="!adjustment" class="row mb-3">
        <label for="transfer-to" class="col-sm-2 col-form-label" :class="{ 'required-star': !adjustment }">A conto</label>
        <div class="col-sm-10">
          <select id="transfer-to" v-model="toId" class="form-select">
            <option :value="null">—</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
        </div>
      </div>
      <div v-if="adjustment" class="row mb-3">
        <label for="transfer-adjust-account" class="col-sm-2 col-form-label" :class="{ 'required-star': adjustment }">Conto</label>
        <div class="col-sm-10">
          <select id="transfer-adjust-account" v-model="adjustAccountId" class="form-select">
            <option :value="null">—</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
          <div class="form-check form-check-inline mt-2">
            <input id="adj-in" v-model="adjustDirection" type="radio" value="in" class="form-check-input" />
            <label for="adj-in" class="form-check-label"> entra (da esterno)</label>
          </div>
          <div class="form-check form-check-inline">
            <input id="adj-out" v-model="adjustDirection" type="radio" value="out" class="form-check-input" />
            <label for="adj-out" class="form-check-label"> esce (verso esterno)</label>
          </div>
        </div>
      </div>
      <div class="row mb-3">
        <div class="offset-sm-2 col-sm-10">
          <div class="form-check">
            <input id="transfer-adjustment" v-model="adjustment" type="checkbox" class="form-check-input" />
            <label for="transfer-adjustment" class="form-check-label">Aggiustamento di saldo (un solo conto)</label>
          </div>
        </div>
      </div>
      <div class="row mb-3">
        <label for="transfer-amount" class="col-sm-2 col-form-label required-star">Importo</label>
        <div class="col-sm-10">
          <input id="transfer-amount" v-model="amount" type="number" step="0.01" min="0.01" class="form-control" required />
        </div>
      </div>
      <div class="row mb-3">
        <label for="transfer-date" class="col-sm-2 col-form-label required-star">Data</label>
        <div class="col-sm-10">
          <input id="transfer-date" v-model="date" type="date" class="form-control" required />
        </div>
      </div>
      <div class="row mb-3">
        <label for="transfer-note" class="col-sm-2 col-form-label required-star">Note</label>
        <div class="col-sm-10">
          <input id="transfer-note" v-model="note" type="text" class="form-control" maxlength="4000" required />
        </div>
      </div>
      <div class="row mb-3">
        <div class="offset-sm-2 col-sm-10">
          <button type="submit" class="btn btn-primary">Salva</button>
          <router-link to="/transfers" class="btn btn-secondary ms-2">Annulla</router-link>
        </div>
      </div>
    </form>
  </div>
</template>
