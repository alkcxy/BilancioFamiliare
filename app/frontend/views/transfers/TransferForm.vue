<script setup lang="ts">
import { ref, onMounted, computed, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { transferService, type TransferPayload } from '../../services/transferService'
import { accountService } from '../../services/accountService'
import { currency, round2 } from '../../utils/format'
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
const targetBalance = ref<number | ''>('')
const currentBalance = ref<number | null>(null)
const submitted = ref(false)
const errors = ref<string[]>([])

const adjustmentDiff = computed(() => {
  if (targetBalance.value === '' || currentBalance.value === null) return null
  return round2(Number(targetBalance.value) - currentBalance.value)
})

let balanceReqSeq = 0

async function loadCurrentBalance() {
  if (!adjustment.value || adjustAccountId.value === null) {
    currentBalance.value = null
    return
  }
  const seq = ++balanceReqSeq
  const accountId = adjustAccountId.value
  try {
    const r = await accountService.balance(accountId, {
      as_of: date.value,
      except_transfer_id: isEdit.value ? (route.params.id as string) : undefined,
    })
    if (seq === balanceReqSeq) currentBalance.value = r.balance
  } catch {
    if (seq === balanceReqSeq) currentBalance.value = null
  }
}

watch([adjustment, adjustAccountId, date], loadCurrentBalance)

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
      if (adjustAccountId.value !== null) {
        const r = await accountService.balance(adjustAccountId.value, { as_of: t.date })
        targetBalance.value = round2(r.balance)
      }
    } else {
      fromId.value = t.from_account_id
      toId.value = t.to_account_id
    }
  }
})

async function submit() {
  submitted.value = true
  errors.value = []
  if (!note.value.trim()) {
    errors.value.push('La nota è obbligatoria.')
    return
  }
  let payload: TransferPayload
  if (adjustment.value) {
    if (adjustAccountId.value === null) {
      errors.value.push("Seleziona il conto dell'aggiustamento.")
      return
    }
    if (targetBalance.value === '') {
      errors.value.push('Inserisci il nuovo saldo del conto.')
      return
    }
    if (adjustmentDiff.value === 0) {
      errors.value.push('Il nuovo saldo coincide con quello attuale: nessuna modifica.')
      return
    }
    payload = { account_id: adjustAccountId.value, target_balance: Number(targetBalance.value), date: date.value, note: note.value.trim() }
  } else {
    if (amount.value === '' || Number(amount.value) <= 0) {
      errors.value.push("L'importo deve essere positivo.")
      return
    }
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
        <label for="transfer-from" class="col-sm-2 col-form-label required-star">Da conto</label>
        <div class="col-sm-10">
          <select id="transfer-from" v-model="fromId" class="form-select">
            <option :value="null">—</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
        </div>
      </div>
      <div v-if="!adjustment" class="row mb-3">
        <label for="transfer-to" class="col-sm-2 col-form-label required-star">A conto</label>
        <div class="col-sm-10">
          <select id="transfer-to" v-model="toId" class="form-select">
            <option :value="null">—</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
        </div>
      </div>
      <div v-if="adjustment" class="row mb-3">
        <label for="transfer-adjust-account" class="col-sm-2 col-form-label required-star">Conto</label>
        <div class="col-sm-10">
          <select id="transfer-adjust-account" v-model="adjustAccountId" class="form-select">
            <option :value="null">—</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
          <div v-if="currentBalance !== null" class="form-text">
            Saldo attuale del conto al {{ date }}: {{ currency(currentBalance) }}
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
      <div v-if="!adjustment" class="row mb-3">
        <label for="transfer-amount" class="col-sm-2 col-form-label required-star">Importo</label>
        <div class="col-sm-10">
          <input id="transfer-amount" v-model="amount" type="number" step="0.01" min="0.01" class="form-control" required />
        </div>
      </div>
      <div v-if="adjustment" class="row mb-3">
        <label for="transfer-target-balance" class="col-sm-2 col-form-label required-star">Nuovo saldo</label>
        <div class="col-sm-10">
          <input id="transfer-target-balance" v-model="targetBalance" type="number" step="0.01" class="form-control" required />
          <div v-if="adjustmentDiff !== null && adjustmentDiff > 0" class="form-text">
            Aggiustamento: +{{ currency(adjustmentDiff) }} (entra nel conto)
          </div>
          <div v-else-if="adjustmentDiff !== null && adjustmentDiff < 0" class="form-text">
            Aggiustamento: −{{ currency(-adjustmentDiff) }} (esce dal conto)
          </div>
          <div v-else-if="adjustmentDiff === 0" class="form-text">
            Il saldo coincide con quello attuale: nessuna modifica.
          </div>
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
