<script setup lang="ts">
import { ref, computed, watch, onMounted, onUnmounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { operationService } from '../../services/operationService'
import { userService } from '../../services/userService'
import { typeService } from '../../services/typeService'
import { withdrawalService } from '../../services/withdrawalService'
import { accountService } from '../../services/accountService'
import { api } from '../../lib/api'
import { currency } from '../../utils/format'
import FormRepeater from './FormRepeater.vue'
import { useAuthStore } from '../../stores/auth'
import type { Account, IncomeCandidate, SpendingLimitStatus, Type, User, Withdrawal } from '../../types'

type DuplicateMatch = {
  id: number; amount: number; date: string; note: string
  kind: 'probable' | 'possible' | 'contextual'
  sign?: string; type_name?: string | null; user_name?: string | null
}

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const isEdit = computed(() => !!route.params.id)

// form fields
const date = ref(new Date().toISOString().slice(0, 10))
const typeId = ref<number | null>(null)
const typeQuery = ref('')
const userId = ref<number | null>(null)
const accountId = ref<number | null>(null)
const sign = ref<'+' | '-' | ''>('')
const amount = ref<number | null>(null)
const note = ref('')
const existingWithdrawalIds = ref<number[]>([])
const existingIncomeWithdrawalId = ref<number | null>(null)
const incomeCandidates = ref<IncomeCandidate[]>([])

// set when creating from a planned occurrence (edit-and-confirm flow)
const sourceOperationId = ref<number | null>(null)
// suppressed occurrence dates of the persisted rule (for the preview)
const suppressedDates = ref<string[]>([])
// already-realized occurrences of the rule (shown as links in the preview)
const realizedDates = ref<{ id: number; date: string }[]>([])

// repeater fields (prefilled from the persisted rule on edit)
const repeat = ref(0)
const intervalRepeat = ref<number | null>(null)
const typeRepeat = ref('')
const weekRepeat = ref('')
const wdayRepeat = ref('')
const lastDateRepeat = ref('')
const dayOfMonthRepeat = ref('1')

// support data
const types = ref<Type[]>([])
const users = ref<User[]>([])
const accounts = ref<Account[]>([])
const withdrawals = ref<Withdrawal[]>([])
const submitted = ref(false)
const errors = ref<string[]>([])

// spending limit feedback (from the backend spending_limit_status endpoint)
const limitStatus = ref<SpendingLimitStatus | null>(null)
const totalAmount = computed(() => limitStatus.value?.total_month ?? null)
const avgAmount = computed(() => limitStatus.value?.avg_month ?? null)

// type dropdown
const showTypeSuggestions = ref(false)

function typeOptionLabel(t: Type): string {
  if (!t.master_type || t.master_type.id === t.id) return t.name
  return `${t.master_type.name} > ${t.name}`
}

const parentTypeIds = computed(() => {
  const ids = new Set<number>()
  types.value.forEach((t) => {
    if (t.master_type_id !== null && t.master_type_id !== t.id) ids.add(t.master_type_id)
  })
  return ids
})

// selectable categories are always listed in alphabetical order
const selectableTypes = computed(() =>
  types.value
    .filter((t) => t.disabled !== true && !parentTypeIds.value.has(t.id))
    .sort((a, b) => a.name.localeCompare(b.name, 'it')),
)

const filteredTypes = computed(() => {
  const q = typeQuery.value.trim().toLowerCase()
  if (!q) return selectableTypes.value
  return selectableTypes.value.filter((t) => typeOptionLabel(t).toLowerCase().includes(q))
})

const selectedAccount = computed(() => accounts.value.find((a) => a.id === accountId.value) ?? null)
const isCashAccount = computed(() => selectedAccount.value?.kind === 'cash')
// From the cash account's opening_date on, cash is tracked via transfers and
// the account balance; the withdrawal workflow only applies to older dates
const newCashFlow = computed(() => {
  const a = selectedAccount.value
  return !!a && a.kind === 'cash' && !!date.value && !!a.opening_date && date.value >= a.opening_date
})
// On a cash account the withdrawal workflow is automatic, no extra flag
const useCash = computed(() => isCashAccount.value && !newCashFlow.value)

// Auto-select open withdrawals FIFO (oldest first) until their remaining
// amounts cover the expense; existing links are kept
const withdrawalIds = computed<number[]>(() => {
  if (sign.value !== '-' || !useCash.value) return []
  const selected = new Set(existingWithdrawalIds.value)
  if (amount.value == null) return [...selected]
  const byDate = [...withdrawals.value]
    .filter((w) => (w.remaining ?? 0) > 0)
    .sort((a, b) => a.date.localeCompare(b.date))
  let covered = withdrawals.value
    .filter((w) => selected.has(w.id))
    .reduce((acc, w) => acc + (w.remaining ?? 0), 0)
  for (const w of byDate) {
    if (covered >= amount.value) break
    if (!selected.has(w.id)) {
      selected.add(w.id)
      covered += w.remaining ?? 0
    }
  }
  return byDate.filter((w) => selected.has(w.id)).map((w) => w.id)
})

const selectedWithdrawals = computed(() =>
  withdrawalIds.value
    .map((id) => withdrawals.value.find((w) => w.id === id))
    .filter((w): w is Withdrawal => !!w),
)

// sum of the remaining amounts of the selected withdrawals
const selectedRemaining = computed(() =>
  selectedWithdrawals.value.reduce((acc, w) => acc + (w.remaining ?? 0), 0),
)

const coverageHint = computed(() => {
  if (sign.value !== '-' || !useCash.value || withdrawalIds.value.length === 0 || amount.value == null) return null
  const missing = amount.value - selectedRemaining.value
  return missing <= 0
    ? { ok: true, text: `I prelievi selezionati coprono l'importo (rimanenti ${currency(selectedRemaining.value)}).` }
    : { ok: false, text: `I prelievi selezionati non coprono l'importo: mancano ${currency(missing)}.` }
})

// A cash income can be linked to an existing withdrawal instead of creating
// a new automatic one: candidates are open withdrawals with the same amount
// and no income operation linked yet.
const isCashIncome = computed(() => sign.value === '+' && isCashAccount.value && !newCashFlow.value)
const incomeCandidateOptions = computed<IncomeCandidate[]>(() => {
  const opts = [...incomeCandidates.value]
  const cur = existingIncomeWithdrawalId.value
  if (cur != null && !opts.some((c) => c.id === cur)) {
    const fromList = withdrawals.value.find((w) => w.id === cur)
    if (fromList) {
      opts.unshift({
        id: fromList.id, date: fromList.date, note: fromList.note, amount: fromList.amount,
        user_id: fromList.user_id, account_id: fromList.account_id, auto: fromList.auto,
      })
    }
  }
  return opts
})

function selectType(t: Type) {
  typeQuery.value = typeOptionLabel(t)
  showTypeSuggestions.value = false
}

// duplicate detection
const duplicates = ref<DuplicateMatch[]>([])
const checkingDuplicates = ref(false)
const contextualMatches = ref<DuplicateMatch[]>([])

const selectedType = computed<Type | null>(
  () => types.value.find((t) => t.id === typeId.value) ?? null,
)

const spendingAlert = computed(() => (sign.value === '-' ? limitStatus.value?.cap ?? null : null))
const applicableLimit = computed(() => limitStatus.value?.limit ?? null)

async function checkTotalAmount() {
  if (!mounted || !typeId.value || !date.value) return
  try {
    limitStatus.value = await operationService.spendingLimitStatus({
      type_id: typeId.value,
      date: date.value,
      amount: amount.value ?? 0,
      sign: (sign.value || '-') as '+' | '-',
      exclude_id: isEdit.value ? Number(route.params.id) : null,
    })
  } catch {
    limitStatus.value = null
  }
}

let limitTimer: ReturnType<typeof setTimeout> | null = null

watch([typeId, date, amount, sign], () => {
  if (limitTimer !== null) clearTimeout(limitTimer)
  if (sign.value === '-') limitTimer = setTimeout(checkTotalAmount, 300)
  else limitStatus.value = null
})

watch(amount, (val) => {
  if (val !== null && val < 0) {
    sign.value = '-'
    amount.value = Math.abs(val)
  }
})

watch(typeQuery, (q) => {
  const match = selectableTypes.value.find((t) => typeOptionLabel(t) === q)
  typeId.value = match?.id ?? null
  if (match) showTypeSuggestions.value = false
})

watch(typeId, (id) => {
  const t = id !== null ? types.value.find((t) => t.id === id) : null
  const label = t ? typeOptionLabel(t) : ''
  if (label !== typeQuery.value) typeQuery.value = label
})

let duplicateTimer: ReturnType<typeof setTimeout> | null = null
let mounted = true

onUnmounted(() => {
  mounted = false
  if (duplicateTimer !== null) clearTimeout(duplicateTimer)
  if (limitTimer !== null) clearTimeout(limitTimer)
  if (incomeTimer !== null) clearTimeout(incomeTimer)
})

watch([date, amount, typeId, note], () => {
  if (isEdit.value) return
  if (duplicateTimer !== null) clearTimeout(duplicateTimer)
  duplicates.value = []
  contextualMatches.value = []
  if (!date.value || (amount.value === null && !typeId.value)) return
  duplicateTimer = setTimeout(checkDuplicates, 600)
})

async function checkDuplicates() {
  checkingDuplicates.value = true
  duplicates.value = []
  contextualMatches.value = []
  try {
    const rows = [{ date: date.value, amount: amount.value, type_id: typeId.value, note: note.value }]
    const results = await api.post<{ index: number; matches: DuplicateMatch[] }[]>(
      '/operations/check_duplicates.json', { rows },
    )
    if (!mounted) return
    duplicates.value = results[0]?.matches ?? []

    const excludeIds = duplicates.value.map((d) => d.id)
    const contextual = await api.post<DuplicateMatch[]>('/operations/check_contextual.json', {
      row: { date: date.value, amount: amount.value, note: note.value, type_id: typeId.value },
      exclude_ids: excludeIds,
    })
    if (!mounted) return
    contextualMatches.value = contextual
  } finally {
    if (mounted) checkingDuplicates.value = false
  }
}

async function loadWithdrawals(userId: number | null) {
  // the picker needs every open withdrawal, not just the first page
  withdrawals.value = await withdrawalService.getListAllPages(userId ?? undefined)
}

let incomeTimer: ReturnType<typeof setTimeout> | null = null
let incomeSeq = 0

async function loadIncomeCandidates() {
  if (!isCashIncome.value || !userId.value || !amount.value || amount.value <= 0) {
    incomeCandidates.value = []
    return
  }
  const seq = ++incomeSeq
  const uid = userId.value
  const amt = amount.value
  const opId = isEdit.value ? Number(route.params.id) : null
  try {
    const res = await withdrawalService.incomeCandidates(uid, amt, opId)
    // drop stale responses: only the last issued request may update the list
    if (seq === incomeSeq) incomeCandidates.value = Array.isArray(res) ? res : []
  } catch {
    // the picker stays usable with no candidates: the income just creates a
    // new automatic withdrawal
    if (seq === incomeSeq) incomeCandidates.value = []
  }
}

watch([sign, accountId, amount, userId], () => {
  if (incomeTimer !== null) clearTimeout(incomeTimer)
  incomeTimer = setTimeout(loadIncomeCandidates, 300)
})

onMounted(async () => {
  const [ts, us, accs] = await Promise.all([typeService.getList(), userService.getList(), accountService.getList()])
  types.value = ts
  users.value = us
  accounts.value = accs

  if (isEdit.value) {
    const op = await operationService.get(route.params.id as string)
    date.value = `${op.year}-${String(op.month).padStart(2, '0')}-${String(op.day).padStart(2, '0')}`
    typeId.value = op.type_id
    userId.value = op.user_id
    accountId.value = op.account_id ?? null
    sign.value = op.sign
    amount.value = op.amount
    note.value = op.note
    existingWithdrawalIds.value = op.withdrawal_ids ?? []
    if (op.sign === '+') existingIncomeWithdrawalId.value = (op.withdrawal_ids ?? [])[0] ?? null
    repeat.value = op.repeat ?? 0
    intervalRepeat.value = op.interval_repeat ?? null
    typeRepeat.value = op.type_repeat ?? ''
    weekRepeat.value = op.week_repeat ?? ''
    wdayRepeat.value = op.wday_repeat ?? ''
    lastDateRepeat.value = op.last_date_repeat ?? ''
    dayOfMonthRepeat.value = op.day_of_month_repeat ?? ''
    suppressedDates.value = op.suppressed ?? []
    realizedDates.value = op.realized ?? []
  } else {
    const q = route.query
    if (q.from_planned) {
      // edit-and-confirm a planned occurrence: prefill from the master, date from the query
      const master = await operationService.get(q.from_planned as string)
      sourceOperationId.value = Number(q.from_planned)
      if (q.date) date.value = q.date as string
      typeId.value = master.type_id
      userId.value = master.user_id
      accountId.value = master.account_id ?? null
      sign.value = master.sign
      amount.value = master.amount
      note.value = master.note ?? ''
      suppressedDates.value = master.suppressed ?? []
      realizedDates.value = master.realized ?? []
    }
    if (q.type_id) {
      const qt = types.value.find((t) => t.id === Number(q.type_id))
      if (qt && qt.disabled !== true && !parentTypeIds.value.has(qt.id)) typeId.value = qt.id
    }
    const qUser = Number(q.user_id)
    if (q.user_id && Number.isInteger(qUser) && users.value.some((u) => u.id === qUser)) {
      userId.value = qUser
    } else {
      userId.value = auth.currentUser?.id ?? null
    }
    if (q.sign === '+' || q.sign === '-') sign.value = q.sign
    const qAmount = Number(q.amount)
    if (Number.isFinite(qAmount) && qAmount > 0) amount.value = qAmount
    if (q.note) note.value = String(q.note)
  }

  await loadWithdrawals(userId.value)

  // Reload the picker when the selected user changes and drop linked
  // withdrawals that do not belong to the new user (the API would reject them)
  watch(userId, async (uid) => {
    await loadWithdrawals(uid)
    const ids = new Set(withdrawals.value.map((w) => w.id))
    existingWithdrawalIds.value = existingWithdrawalIds.value.filter((id) => ids.has(id))
    if (existingIncomeWithdrawalId.value != null && !ids.has(existingIncomeWithdrawalId.value)) {
      existingIncomeWithdrawalId.value = null
    }
  })
})

// expenses draw from the selected withdrawals; an income links at most one
// existing withdrawal chosen by the user
const payloadWithdrawalIds = computed<number[]>(() => {
  if (sign.value === '-') return withdrawalIds.value
  return existingIncomeWithdrawalId.value != null ? [existingIncomeWithdrawalId.value] : []
})

async function ruleDateAction(action: 'suppress' | 'unsuppress', date: string) {
  const id = isEdit.value ? Number(route.params.id) : sourceOperationId.value
  if (!id) return
  try {
    const res = await operationService[action](id, date)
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
  if (!date.value) errors.value.push('La data è obbligatoria.')
  if (!typeId.value) errors.value.push('Il tipo è obbligatorio.')
  if (!userId.value) errors.value.push('L\'utente è obbligatorio.')
  if (!sign.value) errors.value.push('Il segno è obbligatorio.')
  if (amount.value == null) errors.value.push('L\'importo è obbligatorio.')
  if (coverageHint.value && !coverageHint.value.ok) {
    errors.value.push(coverageHint.value.text)
  }
  if (errors.value.length) return

  const payload: Parameters<typeof operationService.post>[0] = {
    date: date.value,
    type_id: typeId.value!,
    user_id: userId.value!,
    account_id: accountId.value,
    sign: sign.value as '+' | '-',
    amount: amount.value!,
    note: note.value,
    withdrawal_ids: payloadWithdrawalIds.value,
  }
  if (sourceOperationId.value) payload.source_operation_id = sourceOperationId.value

  // always sent, also on edit: repeat=0 deactivates an existing rule
  payload.repeat = repeat.value === 1 ? 1 : 0
  if (repeat.value === 1) {
    payload.interval_repeat = intervalRepeat.value ?? undefined
    payload.type_repeat = typeRepeat.value
    payload.wday_repeat = wdayRepeat.value
    payload.week_repeat = weekRepeat.value
    payload.last_date_repeat = lastDateRepeat.value
    if (dayOfMonthRepeat.value !== '') {
      payload.day_of_month_repeat = dayOfMonthRepeat.value
    }
  }

  try {
    const saved = isEdit.value
      ? await operationService.put(route.params.id as string, payload)
      : await operationService.post(payload)
    router.push(`/operations/${saved.id}`)
  } catch (e) {
    errors.value.push(e instanceof Error ? e.message : 'Errore di salvataggio.')
  }
}
</script>

<template>
  <div>
    <h1>{{ isEdit ? 'Modifica operazione' : 'Nuova operazione' }}</h1>
    <div v-if="errors.length" class="alert alert-danger">
      <p v-for="e in errors" :key="e" class="mb-0">{{ e }}</p>
    </div>
    <form novalidate @submit.prevent="submit">

      <div class="row mb-3">
        <label for="op-date" class="col-sm-2 col-form-label required-star">Data</label>
        <div class="col-sm-10">
          <input id="op-date" v-model="date" type="date" class="form-control" required />
        </div>
      </div>

      <FormRepeater
        :date="date"
        :repeat="repeat"
        :interval-repeat="intervalRepeat"
        :type-repeat="typeRepeat"
        :week-repeat="weekRepeat"
        :wday-repeat="wdayRepeat"
        :last-date-repeat="lastDateRepeat"
        :day-of-month-repeat="dayOfMonthRepeat"
        :suppressed="suppressedDates"
        :realized="realizedDates"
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
        <label for="op-type" class="col-sm-2 col-form-label required-star">Tipo</label>
        <div class="col-sm-10">
          <div class="position-relative">
            <input id="op-type" v-model="typeQuery" type="text" class="form-control"
                   autocomplete="off" required
                   @focus="showTypeSuggestions = true"
                   @blur="showTypeSuggestions = false" />
            <ul v-if="showTypeSuggestions && filteredTypes.length"
                class="list-group position-absolute w-100 shadow-sm mb-0"
                style="z-index:1050; max-height:200px; overflow-y:auto; top:100%;">
              <li v-for="t in filteredTypes" :key="t.id"
                  class="list-group-item list-group-item-action py-1 small"
                  @mousedown.prevent="selectType(t)">
                {{ typeOptionLabel(t) }}
              </li>
            </ul>
          </div>
        </div>
      </div>

      <div class="row mb-3">
        <label for="op-user" class="col-sm-2 col-form-label required-star">Utente</label>
        <div class="col-sm-10">
          <select id="op-user" v-model.number="userId" class="form-control" required>
            <option :value="null" disabled>Seleziona</option>
            <option v-for="u in users" :key="u.id" :value="u.id">{{ u.name }}</option>
          </select>
        </div>
      </div>

      <div class="row mb-3">
        <label for="op-account" class="col-sm-2 col-form-label" :class="{ 'required-star': !isEdit }">Conto</label>
        <div class="col-sm-10">
          <select id="op-account" v-model.number="accountId" class="form-control">
            <option :value="null">Nessuno</option>
            <option v-for="a in accounts" :key="a.id" :value="a.id">{{ a.name }}</option>
          </select>
        </div>
      </div>

      <div class="row mb-3">
        <label for="op-sign" class="col-sm-2 col-form-label required-star">Segno</label>
        <div class="col-sm-10">
          <select id="op-sign" v-model="sign" class="form-control" required>
            <option value="">Seleziona</option>
            <option value="+">Entrata</option>
            <option value="-">Uscita</option>
          </select>
        </div>
      </div>

      <div class="row mb-3">
        <label for="op-amount" class="col-sm-2 col-form-label required-star">Importo</label>
        <div class="col-sm-10">
          <input id="op-amount" v-model.number="amount" type="number" step="0.01" class="form-control mb-2" required />

          <!-- Spending limit feedback -->
          <template v-if="sign === '-' && selectedType?.spending_roof != null">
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

      <div v-if="sign === '-' && useCash" id="op-withdrawals" class="row mb-3">
        <label class="col-sm-2 col-form-label">Prelievi</label>
        <div class="col-sm-10">
          <div v-if="coverageHint" id="coverage-hint" class="alert mb-2 py-2"
               :class="coverageHint.ok ? 'alert-success' : 'alert-warning'">
            {{ coverageHint.text }}
          </div>
          <ul v-if="selectedWithdrawals.length" id="op-withdrawals-list" class="list-group">
            <li v-for="w in selectedWithdrawals" :key="w.id" class="list-group-item py-1 small"
                :data-withdrawal-id="w.id">
              {{ w.date }} — {{ currency(w.amount) }}<template v-if="w.remaining != null"> (rimanenti {{ currency(w.remaining) }})</template><template v-if="w.note"> ({{ w.note }})</template>
            </li>
          </ul>
          <p v-else class="text-muted small mb-0">Nessun prelievo selezionato.</p>
        </div>
      </div>

      <div v-if="isCashIncome" class="row mb-3">
        <label for="op-income-withdrawal" class="col-sm-2 col-form-label">Prelievo esistente</label>
        <div class="col-sm-10">
          <select id="op-income-withdrawal" v-model.number="existingIncomeWithdrawalId" class="form-control">
            <option :value="null">Nuovo prelievo automatico</option>
            <option v-for="c in incomeCandidateOptions" :key="c.id" :value="c.id">
              {{ c.date }} — {{ currency(c.amount) }}<template v-if="c.note"> ({{ c.note }})</template>
            </option>
          </select>
          <div v-if="incomeCandidateOptions.length" class="form-text">
            Prelievi aperti con lo stesso importo e senza un'entrata associata.
          </div>
        </div>
      </div>

      <div class="row mb-3">
        <label for="op-note" class="col-sm-2 col-form-label">Note</label>
        <div class="col-sm-10">
          <textarea id="op-note" v-model="note" class="form-control" maxlength="4000" />
        </div>
      </div>

      <!-- Duplicate detection (create mode only) -->
      <div v-if="!isEdit && (checkingDuplicates || duplicates.length > 0 || contextualMatches.length > 0)" class="row mb-3">
        <div class="col-sm-10 offset-sm-2">
          <div v-if="checkingDuplicates" class="text-muted small">
            <span class="spinner-border spinner-border-sm me-1"></span>
            Controllo duplicati…
          </div>
          <template v-else>
            <div v-if="duplicates.some(d => d.kind === 'probable')" class="alert alert-warning py-2 mb-2">
              <strong>Probabile duplicato</strong> — potrebbe essere già presente
            </div>
            <div v-else-if="duplicates.length" class="alert alert-info py-2 mb-2">
              <strong>Da verificare</strong> — trovati record simili
            </div>

            <div class="table-responsive">
            <table v-if="duplicates.length || contextualMatches.length" class="table table-sm table-bordered mb-0">
              <thead class="table-light">
                <tr>
                  <th>Tipo</th>
                  <th>Data</th>
                  <th>Importo</th>
                  <th>Nota</th>
                  <th>Categoria</th>
                  <th>Utente</th>
                  <th></th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="m in duplicates" :key="m.id"
                    :class="{ 'table-warning': m.kind === 'probable', 'table-info': m.kind === 'possible' }">
                  <td>
                    <span v-if="m.kind === 'probable'" class="badge bg-warning text-dark">Probabile</span>
                    <span v-else class="badge bg-info text-dark">Possibile</span>
                  </td>
                  <td>{{ m.date }}</td>
                  <td>{{ currency(m.amount) }}</td>
                  <td>{{ m.note }}</td>
                  <td>{{ m.type_name }}</td>
                  <td>{{ m.user_name }}</td>
                  <td><a :href="`/operations/${m.id}`" target="_blank" class="btn btn-sm btn-outline-secondary py-0">Apri</a></td>
                </tr>
                <tr v-for="m in contextualMatches" :key="'ctx-' + m.id">
                  <td><span class="badge bg-secondary">Stesso mese</span></td>
                  <td>{{ m.date }}</td>
                  <td>{{ currency(m.amount) }}</td>
                  <td>{{ m.note }}</td>
                  <td>{{ m.type_name }}</td>
                  <td>{{ m.user_name }}</td>
                  <td><a :href="`/operations/${m.id}`" target="_blank" class="btn btn-sm btn-outline-secondary py-0">Apri</a></td>
                </tr>
              </tbody>
            </table>
            </div>
          </template>
        </div>
      </div>

      <div class="d-flex gap-2 mb-3">
        <router-link v-if="isEdit" :to="`/operations/${route.params.id}`" class="btn btn-dark">
          Indietro
        </router-link>
        <button type="submit" class="btn btn-primary">Salva</button>
      </div>
    </form>
  </div>
</template>
