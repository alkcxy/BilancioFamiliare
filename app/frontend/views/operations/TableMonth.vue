<script setup lang="ts">
import { ref, computed } from 'vue'
import { sumAmounts } from '../../utils/operationsGrouping'
import { limitAmount } from '../../utils/spendingLimit'
import { currency } from '../../utils/format'
import type { CalendarTransfer, Operation } from '../../types'

const props = defineProps<{ operations: Operation[]; transfers?: CalendarTransfer[] }>()
const emit = defineEmits<{
  destroy: [id: number]
  realize: [payload: { id: number; date: string }]
  suppress: [payload: { id: number; date: string }]
  'destroy-transfer': [id: number]
  'realize-transfer': [payload: { id: number; date: string }]
  'suppress-transfer': [payload: { id: number; date: string }]
}>()

// one flat list: operations and transfers interleaved, sorted by day
type Row =
  | { kind: 'operation'; op: Operation }
  | { kind: 'transfer'; t: CalendarTransfer }

function dayOf(r: Row): number {
  return r.kind === 'operation' ? r.op.day : r.t.day
}

function amountOf(r: Row): number {
  return r.kind === 'operation' ? Number(r.op.amount) : Number(r.t.amount)
}

function idOf(r: Row): number {
  return r.kind === 'operation' ? r.op.id : (r.t.id ?? 0)
}

const rows = computed<Row[]>(() => {
  const list: Row[] = [
    ...props.operations.map((op) => ({ kind: 'operation' as const, op })),
    ...(props.transfers ?? []).map((t) => ({ kind: 'transfer' as const, t })),
  ]
  return list.sort((a, b) => dayOf(a) - dayOf(b) || idOf(a) - idOf(b))
})

// no visual grouping: every row stands on its own. The Subtotale cell shows
// the month total of the row's own bucket, so only rows that genuinely share
// a category (and sign, for operations) show the same number. Transfers
// without a category get no subtotal.
const operationSubtotals = computed(() => {
  const totals = new Map<string, number>()
  for (const op of props.operations) {
    const key = `${op.type_id}|${op.sign}`
    totals.set(key, (totals.get(key) ?? 0) + Number(op.amount))
  }
  return totals
})

const transferSubtotals = computed(() => {
  const totals = new Map<number, number>()
  for (const t of props.transfers ?? []) {
    if (!t.type) continue
    totals.set(t.type.id, (totals.get(t.type.id) ?? 0) + Number(t.amount))
  }
  return totals
})

function subtotalOf(r: Row): string {
  if (r.kind === 'operation') {
    const total = operationSubtotals.value.get(`${r.op.type_id}|${r.op.sign}`) ?? 0
    return currency(total)
  }
  if (!r.t.type) return '—'
  return currency(transferSubtotals.value.get(r.t.type.id) ?? 0)
}

function signTotal(sign: string): number {
  return sumAmounts(props.operations.filter((op) => op.sign === sign))
}

const monthBalance = computed(() =>
  props.operations.reduce((acc, op) => acc + (op.sign === '+' ? op.amount : -op.amount), 0),
)

const transfersTotal = computed(() => (props.transfers ?? []).reduce((acc, t) => acc + Number(t.amount), 0))

// spending limit highlighting, per row now that there are no type groups:
// every debit row of a type over its monthly limit gets the class
const spendingTotals = computed(() => {
  const totals = new Map<number, number>()
  for (const op of props.operations) {
    if (op.sign !== '-') continue
    totals.set(op.type_id, (totals.get(op.type_id) ?? 0) + Number(op.amount))
  }
  return totals
})

function limitClass(op: Operation): string {
  if (op.sign !== '-') return ''
  const total = spendingTotals.value.get(op.type_id) ?? 0
  const entry = op.type.spending_limit ? limitAmount(op.type.spending_limit, op.date) : undefined
  if (entry) return entry.amount < total ? 'table-danger' : ''
  return op.type.spending_roof != null && op.type.spending_roof < total ? 'table-warning' : ''
}

function spendingLimitEntry(op: Operation) {
  if (!op.type.spending_limit) return null
  return limitAmount(op.type.spending_limit, op.date)
}

function rowClass(r: Row): string[] {
  if (r.kind === 'operation') return [limitClass(r.op), r.op.planned ? 'table-secondary' : '']
  return [r.t.planned ? 'table-secondary' : '']
}

function tipoLabel(r: Row): string {
  if (r.kind === 'operation') return r.op.type.name
  if (r.t.type?.name) return r.t.type.name
  return r.t.adjustment ? 'Aggiustamento' : 'Trasferimento'
}

function userName(r: Row): string {
  return r.kind === 'operation' ? r.op.user.name : (r.t.user?.name ?? '')
}

function fromName(r: Row): string {
  if (r.kind === 'operation') return r.op.sign === '-' ? (r.op.account?.name ?? '') : ''
  return r.t.from_account?.name ?? ''
}

function toName(r: Row): string {
  if (r.kind === 'operation') return r.op.sign === '+' ? (r.op.account?.name ?? '') : ''
  return r.t.to_account?.name ?? ''
}

// "+" prefills a similar movement: type and sign for operations, accounts
// and amount for transfers
function plusQuery(r: Row): string {
  if (r.kind === 'operation') return `/operations/new?type_id=${r.op.type_id}&sign=${r.op.sign}`
  const params = new URLSearchParams()
  if (r.t.from_account) params.set('from', String(r.t.from_account.id))
  if (r.t.to_account) params.set('to', String(r.t.to_account.id))
  params.set('amount', String(r.t.amount))
  return `/transfers/new?${params.toString()}`
}

// note popups are keyed by kind + id: operation and transfer ids can collide
const activeNote = ref<string | null>(null)

function toggleNote(key: string) {
  activeNote.value = activeNote.value === key ? null : key
}

function noteKey(r: Row): string {
  return r.kind === 'operation' ? `op-${r.op.id}` : `tr-${r.t.id}`
}

function rowKey(r: Row): string {
  if (r.kind === 'operation') return r.op.planned ? `planned-${r.op.master_id}-${r.op.date}` : `op-${r.op.id}`
  return r.t.planned ? `tr-planned-${r.t.master_id}-${r.t.date}` : `tr-${r.t.id}`
}

function noteOf(r: Row): string | null {
  return r.kind === 'operation' ? r.op.note : r.t.note
}

function isPlanned(r: Row): boolean {
  return r.kind === 'operation' ? !!r.op.planned : !!r.t.planned
}

function masterId(r: Row): number | null {
  return r.kind === 'operation' ? (r.op.master_id ?? null) : (r.t.master_id ?? null)
}

function rowDate(r: Row): string {
  return r.kind === 'operation' ? r.op.date : r.t.date
}

function rowId(r: Row): number | null {
  return r.kind === 'operation' ? r.op.id : r.t.id
}
</script>

<template>
  <div class="table-responsive">
  <table class="table table-hover" @click="activeNote = null">
    <thead>
      <tr>
        <th>Tipo</th>
        <th>Subtotale</th>
        <th>Giorno</th>
        <th>Utente</th>
        <th>Conto in uscita</th>
        <th>Conto in entrata</th>
        <th>Importo</th>
        <th>Note</th>
        <th colspan="3"></th>
      </tr>
    </thead>

    <tbody>
      <tr v-for="r in rows" :key="rowKey(r)" :class="rowClass(r)">
        <td>
          {{ tipoLabel(r) }}
          <router-link
            :to="plusQuery(r)"
            class="btn btn-info btn-sm float-end"
            :title="r.kind === 'operation' ? `Aggiungi ${tipoLabel(r)}` : 'Aggiungi trasferimento simile'"
          >+</router-link>
          <template v-if="r.kind === 'operation' && r.op.type.spending_roof">
            <br />
            <small v-if="!r.op.type.spending_limit || !spendingLimitEntry(r.op)">
              Tetto: ({{ currency(r.op.type.spending_roof) }})
            </small>
            <small v-else-if="spendingLimitEntry(r.op)">
              Tetto: ({{ currency(spendingLimitEntry(r.op)!.amount) }})
            </small>
          </template>
        </td>
        <td>{{ subtotalOf(r) }}</td>
        <td>{{ dayOf(r) }}</td>
        <td>{{ userName(r) }}</td>
        <td>{{ fromName(r) }}</td>
        <td>{{ toName(r) }}</td>
        <td :class="r.kind === 'operation' && r.op.sign === '-' ? 'negative' : ''">{{ currency(amountOf(r)) }}</td>
        <td>
          <div v-if="noteOf(r) && !isPlanned(r) && rowId(r)" style="position:relative">
            <button type="button" class="btn btn-info btn-sm" @click.stop="toggleNote(noteKey(r))">Note</button>
            <div
              v-if="activeNote === noteKey(r)"
              class="card shadow"
              style="position:absolute;z-index:1050;min-width:200px;max-width:320px;left:0;top:110%"
            >
              <div class="card-body p-2">
                <small style="white-space:pre-wrap">{{ noteOf(r) }}</small>
              </div>
            </div>
          </div>
        </td>
        <td colspan="3">
          <div class="d-flex flex-wrap gap-1 align-items-center">
            <template v-if="!isPlanned(r) && rowId(r)">
              <template v-if="r.kind === 'operation'">
                <router-link :to="`/operations/${r.op.id}`" class="btn btn-primary btn-sm">ℹ</router-link>
                <router-link :to="`/operations/${r.op.id}/edit`" class="btn btn-warning btn-sm">✏</router-link>
                <button type="button" class="btn btn-danger btn-sm" @click="emit('destroy', r.op.id)">🗑</button>
              </template>
              <template v-else>
                <router-link :to="`/transfers/${r.t.id}/edit`" class="btn btn-warning btn-sm" title="Modifica il trasferimento">✏</router-link>
                <button type="button" class="btn btn-danger btn-sm" title="Elimina il trasferimento" @click="emit('destroy-transfer', r.t.id!)">🗑</button>
              </template>
            </template>
            <template v-else-if="isPlanned(r) && masterId(r) != null">
              <span class="badge text-bg-secondary" title="Occorrenza prevista dalla ricorrenza">prevista</span>
              <router-link
                v-if="r.kind === 'operation'"
                class="btn btn-warning btn-sm"
                title="Modifica dettagli e conferma questa occorrenza"
                :to="`/operations/new?from_planned=${masterId(r)}&date=${rowDate(r)}`"
              >✏</router-link>
              <button
                type="button"
                class="btn btn-success btn-sm"
                :title="r.kind === 'operation' ? 'Conferma come operazione reale' : 'Conferma come trasferimento reale'"
                @click="r.kind === 'operation' ? emit('realize', { id: masterId(r)!, date: rowDate(r) }) : emit('realize-transfer', { id: masterId(r)!, date: rowDate(r) })"
              >✓</button>
              <button
                type="button"
                class="btn btn-danger btn-sm"
                title="Elimina questa occorrenza prevista"
                @click="r.kind === 'operation' ? emit('suppress', { id: masterId(r)!, date: rowDate(r) }) : emit('suppress-transfer', { id: masterId(r)!, date: rowDate(r) })"
              >🗑</button>
            </template>
          </div>
        </td>
      </tr>
    </tbody>

    <tbody>
      <tr>
        <th colspan="2">Totale Spese: {{ currency(signTotal('-')) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr>
        <th colspan="2">Totale Entrate: {{ currency(signTotal('+')) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr v-if="transfersTotal">
        <th colspan="2">Totale Trasferimenti: {{ currency(transfersTotal) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr>
        <th>Saldo</th>
        <th>{{ currency(monthBalance) }}</th>
        <th colspan="9"></th>
      </tr>
    </tbody>
  </table>
  </div>
</template>
