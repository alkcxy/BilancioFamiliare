<script setup lang="ts">
import { ref, onMounted, computed, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { transferService, type TransferPayload } from '../../services/transferService'
import { accountService } from '../../services/accountService'
import { typeService } from '../../services/typeService'
import { operationService } from '../../services/operationService'
import { currency, round2 } from '../../utils/format'
import { selectableTypes, typeOptionLabel } from '../../utils/typeOptions'
import FormRepeater from '../../components/FormRepeater.vue'
import type { Account, SpendingLimitStatus, Type } from '../../types'

const route = useRoute()
const router = useRouter()

const isEdit = computed(() => !!route.params.id)
const accounts = ref<Account[]>([])
const types = ref<Type[]>([])
const fromId = ref<number | null>(null)
const toId = ref<number | null>(null)
const typeId = ref<number | null>(null)
const amount = ref<number | ''>('')
const date = ref(new Date().toISOString().slice(0, 10))
const note = ref('')
const adjustment = ref(false)
const adjustAccountId = ref<number | null>(null)
const targetBalance = ref<number | ''>('')
const currentBalance = ref<number | null>(null)
const submitted = ref(false)
const errors = ref<string[]>([])

// repeater fields (prefilled from the persisted rule on edit)
const repeat = ref(0)
const intervalRepeat = ref<number | null>(null)
const typeRepeat = ref('')
const weekRepeat = ref('')
const wdayRepeat = ref('')
const lastDateRepeat = ref('')
const dayOfMonthRepeat = ref('1')
// suppressed occurrence dates of the persisted rule (edit) or chosen locally
// while creating, before any rule is persisted
const suppressedDates = ref<string[]>([])
const createSuppressedDates = ref<string[]>([])
const realizedDates = ref<{ id: number; date: string }[]>([])

const effectiveSuppressedDates = computed(() => (isEdit.value ? suppressedDates.value : createSuppressedDates.value))

// a one-side row with a category would be an operation, not a transfer: the
// category select stays on the two-sides form only
const categoryOptions = computed(() => selectableTypes(types.value))

// spending limit feedback, same endpoint and alerts as the operation form.
// The cash direction comes from the selected accounts, mirroring the backend
// SIGNED_AMOUNT_SQL: only money leaving the spendable perimeter (to an
// investment account) is a cost; internal giroconti and withdrawals are not.
const selectedType = computed<Type | null>(() => types.value.find((t) => t.id === typeId.value) ?? null)

const costDirection = computed(() => {
  if (adjustment.value) return false
  const from = accounts.value.find((a) => a.id === fromId.value)
  const to = accounts.value.find((a) => a.id === toId.value)
  if (!from || !to) return false
  if (from.kind === 'investment') return false
  return to.kind === 'investment'
})

const limitStatus = ref<SpendingLimitStatus | null>(null)
const totalAmount = computed(() => limitStatus.value?.total_month ?? null)
const avgAmount = computed(() => limitStatus.value?.avg_month ?? null)
const spendingAlert = computed(() => (costDirection.value ? limitStatus.value?.cap ?? null : null))
const applicableLimit = computed(() => limitStatus.value?.limit ?? null)

async function checkTotalAmount() {
  if (!typeId.value || !date.value || amount.value === '') return
  try {
    limitStatus.value = await operationService.spendingLimitStatus({
      type_id: typeId.value,
      date: date.value,
      amount: Number(amount.value),
      sign: '-',
      exclude_id: isEdit.value ? Number(route.params.id) : null,
    })
  } catch {
    limitStatus.value = null
  }
}

let limitTimer: ReturnType<typeof setTimeout> | null = null

watch([typeId, date, amount, fromId, toId, adjustment], () => {
  if (limitTimer !== null) clearTimeout(limitTimer)
  if (costDirection.value && typeId.value) limitTimer = setTimeout(checkTotalAmount, 300)
  else limitStatus.value = null
})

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
  const [accs, ts] = await Promise.all([accountService.getList(), typeService.getList()])
  accounts.value = accs
  types.value = ts
  if (!isEdit.value) {
    const q = route.query ?? {}
    const fromQ = Number(q.from)
    const toQ = Number(q.to)
    if (Number.isInteger(fromQ) && fromQ > 0 && accounts.value.some(a => a.id === fromQ)) fromId.value = fromQ
    if (Number.isInteger(toQ) && toQ > 0 && accounts.value.some(a => a.id === toQ)) toId.value = toQ
    // "+" from a calendar transfer group: prefill the amount too
    const qAmount = Number(q.amount)
    if (q.amount && Number.isFinite(qAmount) && qAmount > 0) amount.value = qAmount
    const qType = Number(q.type_id)
    if (Number.isInteger(qType) && qType > 0 && types.value.some(t => t.id === qType)) typeId.value = qType
  }
  if (isEdit.value) {
    const t = await transferService.get(route.params.id as string)
    amount.value = t.amount
    date.value = t.date
    note.value = t.note ?? ''
    typeId.value = t.type_id ?? null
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
    repeat.value = t.repeat ?? 0
    intervalRepeat.value = t.interval_repeat ?? null
    typeRepeat.value = t.type_repeat ?? ''
    weekRepeat.value = t.week_repeat ?? ''
    wdayRepeat.value = t.wday_repeat ?? ''
    lastDateRepeat.value = t.last_date_repeat ?? ''
    dayOfMonthRepeat.value = t.day_of_month_repeat ?? ''
    suppressedDates.value = t.suppressed ?? []
    realizedDates.value = t.realized ?? []
  }
})

async function ruleDateAction(action: 'suppress' | 'unsuppress', date: string) {
  if (!isEdit.value) {
    if (action === 'suppress') {
      if (!createSuppressedDates.value.includes(date)) createSuppressedDates.value.push(date)
    } else {
      createSuppressedDates.value = createSuppressedDates.value.filter((d) => d !== date)
    }
    return
  }
  try {
    const res = await transferService[action](Number(route.params.id), date)
    suppressedDates.value = res.suppressed
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore.')
  }
}

async function unsuppress(date: string) {
  await ruleDateAction('unsuppress', date)
}

async function suppressDate(date: string) {
  await ruleDateAction('suppress', date)
}

async function submit() {
  submitted.value = true
  errors.value = []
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
    payload = { account_id: adjustAccountId.value, target_balance: Number(targetBalance.value), date: date.value, note: note.value.trim(), type_id: null }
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
    payload = { from_account_id: fromId.value, to_account_id: toId.value, amount: Number(amount.value), date: date.value, note: note.value.trim(), type_id: typeId.value }
  }

  // always sent, also on edit: repeat=0 deactivates an existing rule;
  // adjustments are one-off balance fixes and never recur
  payload.repeat = !adjustment.value && repeat.value === 1 ? 1 : 0
  if (payload.repeat === 1) {
    payload.interval_repeat = intervalRepeat.value ?? undefined
    payload.type_repeat = typeRepeat.value
    payload.wday_repeat = wdayRepeat.value
    payload.week_repeat = weekRepeat.value
    payload.last_date_repeat = lastDateRepeat.value
    if (dayOfMonthRepeat.value !== '') {
      payload.day_of_month_repeat = dayOfMonthRepeat.value
    }
    if (!isEdit.value) payload.suppressed_dates = createSuppressedDates.value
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
      <div v-if="!adjustment" class="row mb-3">
        <label for="transfer-type" class="col-sm-2 col-form-label">Categoria</label>
        <div class="col-sm-10">
          <select id="transfer-type" v-model="typeId" class="form-select">
            <option :value="null">—</option>
            <option v-for="t in categoryOptions" :key="t.id" :value="t.id">{{ typeOptionLabel(t) }}</option>
          </select>
          <div class="form-text">Facoltativa: serve a contare il trasferimento nei limiti della categoria.</div>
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

          <!-- Spending limit feedback, same alerts as the operation form -->
          <template v-if="costDirection && selectedType?.spending_roof != null">
            <div v-if="!selectedType.spending_limit" class="alert alert-light">
              Tetto di spesa per {{ selectedType.name }}: {{ currency(selectedType.spending_roof) }}
            </div>
            <div v-else-if="applicableLimit" class="alert alert-light">
              Tetto di spesa per {{ selectedType.name }}: {{ currency(applicableLimit.amount) }}
            </div>
            <div v-if="spendingAlert === 1" class="alert alert-danger">
              È stato superato il tetto di spesa mensile per questa categoria.
              <br />Totale del mese: {{ currency(totalAmount) }}
            </div>
            <div v-else-if="spendingAlert === 0" class="alert alert-warning">
              È stato superato il tetto di spesa mensile per questa categoria.
              <br />Totale del mese: {{ currency(totalAmount) }}
            </div>
            <div v-else-if="spendingAlert === null && totalAmount !== null" class="alert alert-info">
              Non è stato superato il tetto di spesa media mensile per questa categoria.
              <br />Media mensile: {{ currency(avgAmount) }}
            </div>
          </template>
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

      <FormRepeater
        v-if="!adjustment"
        :date="date"
        :repeat="repeat"
        :interval-repeat="intervalRepeat"
        :type-repeat="typeRepeat"
        :week-repeat="weekRepeat"
        :wday-repeat="wdayRepeat"
        :last-date-repeat="lastDateRepeat"
        :day-of-month-repeat="dayOfMonthRepeat"
        :suppressed="effectiveSuppressedDates"
        :realized="realizedDates"
        :realized-link="(id: number) => `/transfers/${id}/edit`"
        realized-label="Trasferimenti già creati:"
        repeat-hint="Se il trasferimento si ripete periodicamente spunta il check."
        @unsuppress="unsuppress"
        @suppress="suppressDate"
        @update:repeat="repeat = $event"
        @update:interval-repeat="intervalRepeat = $event"
        @update:type-repeat="typeRepeat = $event"
        @update:week-repeat="weekRepeat = $event"
        @update:wday-repeat="wdayRepeat = $event"
        @update:last-date-repeat="lastDateRepeat = $event"
        @update:day-of-month-repeat="dayOfMonthRepeat = $event"
      />
      <div class="row mb-3">
        <label for="transfer-note" class="col-sm-2 col-form-label">Note</label>
        <div class="col-sm-10">
          <input id="transfer-note" v-model="note" type="text" class="form-control" maxlength="4000" />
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
