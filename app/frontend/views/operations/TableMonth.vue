<script setup lang="ts">
import { ref, computed } from 'vue'
import { limitAmount } from '../../utils/spendingLimit'
import { directionOfOperation, signedAmountOfTransfer, signedValueOf } from '../../utils/cashDirection'
import { currency } from '../../utils/format'
import type { CalendarTransfer, Direction, Operation } from '../../types'

const props = defineProps<{ operations: Operation[]; transfers?: CalendarTransfer[] }>()
const emit = defineEmits<{
  destroy: [id: number]
  realize: [payload: { id: number; date: string }]
  suppress: [payload: { id: number; date: string }]
  'destroy-transfer': [id: number]
  'realize-transfer': [payload: { id: number; date: string }]
  'suppress-transfer': [payload: { id: number; date: string }]
}>()

type Row =
  | { kind: 'operation'; op: Operation }
  | { kind: 'transfer'; t: CalendarTransfer }

type Group = { label: string; rows: Row[]; total: number }

function dayOf(r: Row): number {
  return r.kind === 'operation' ? r.op.day : r.t.day
}

function amountOf(r: Row): number {
  return r.kind === 'operation' ? Number(r.op.amount) : Number(r.t.amount)
}

// Cash direction of a row, from the backend field with a sign-based fallback
// for operation rows serialized before the field existed (stale fragments).
function directionOf(r: Row): Direction {
  return r.kind === 'operation' ? directionOfOperation(r.op) : r.t.direction
}

// Net signed amount computed by the backend (costs positive, refunds negative,
// internal giroconti zero). The fallback covers rows serialized before the
// field existed (stale cache fragments) and derives it from the direction.
function signedAmountOf(r: Row): number {
  if (r.kind === 'operation') {
    const s = r.op.signed_amount
    return typeof s === 'number' ? s : signedValueOf(directionOfOperation(r.op), amountOf(r))
  }
  return signedAmountOfTransfer(r.t)
}

// Subtotals are net signed for groups with cost rows, so they match the
// savings card and the limit check. Groups without cost rows (pure income,
// pure internal, account pairs) keep the gross moved amount, always positive.
function groupTotal(rows: Row[]): number {
  if (rows.some((r) => signedAmountOf(r) > 0)) {
    return rows.reduce((acc, r) => acc + signedAmountOf(r), 0)
  }
  return rows.reduce((acc, r) => acc + amountOf(r), 0)
}

function idOf(r: Row): number {
  return r.kind === 'operation' ? r.op.id : (r.t.id ?? 0)
}

function pairLabel(t: CalendarTransfer): string {
  return `${t.from_account?.name ?? '—'} → ${t.to_account?.name ?? '—'}`
}

function push(map: Map<string, Row[]>, label: string, r: Row) {
  const list = map.get(label) ?? []
  list.push(r)
  map.set(label, list)
}

function toGroups(map: Map<string, Row[]>): Group[] {
  return [...map.entries()]
    .sort(([a], [b]) => a.localeCompare(b, 'it'))
    .map(([label, rs]) => ({
      label,
      rows: [...rs].sort((a, b) => dayOf(a) - dayOf(b) || idOf(a) - idOf(b)),
      total: groupTotal(rs),
    }))
}

const rows = computed<Row[]>(() => [
  ...props.operations.map((op) => ({ kind: 'operation' as const, op })),
  ...(props.transfers ?? []).map((t) => ({ kind: 'transfer' as const, t })),
])

// one alphabetical flow of groups, no income/expense split: the two account
// columns already show the direction. Operations group by category; transfers
// with a category join that category group; transfers without a category
// group by account pair. Only rows that genuinely share a label share a
// group and its subtotal.
const groups = computed<Group[]>(() => {
  const map = new Map<string, Row[]>()
  for (const r of rows.value) {
    if (r.kind === 'operation') {
      push(map, r.op.type.name, r)
    } else {
      push(map, r.t.type?.name ?? pairLabel(r.t), r)
    }
  }
  return toGroups(map)
})

// Footer: three counters plus two balances. Entrate are flows from outside
// into own accounts (income), Uscite flows out toward outside (cost),
// Investiti the net flow into investment accounts (invested minus
// disinvested). Internal giroconti between own accounts count in none.
const totaleEntrate = computed(() =>
  rows.value.filter((r) => directionOf(r) === 'income').reduce((acc, r) => acc + amountOf(r), 0),
)
const totaleUscite = computed(() =>
  rows.value.filter((r) => directionOf(r) === 'cost').reduce((acc, r) => acc + amountOf(r), 0),
)
const totaleInvestiti = computed(() =>
  rows.value
    .filter((r) => ['invested', 'disinvested'].includes(directionOf(r)))
    .reduce((acc, r) => acc + signedAmountOf(r), 0),
)
const saldoSpendibile = computed(() => totaleEntrate.value - totaleUscite.value - totaleInvestiti.value)
const saldoPatrimonio = computed(() => totaleEntrate.value - totaleUscite.value)

function firstDebitOp(group: Group): Operation | null {
  for (const r of group.rows) {
    if (r.kind === 'operation' && r.op.sign === '-') return r.op
  }
  return null
}

// spending limit highlighting on the first row of a group, like the
// original operations table; the group total counts categorized transfers too
function groupLimitClass(group: Group): string {
  const op = firstDebitOp(group)
  if (!op) return ''
  const entry = op.type.spending_limit ? limitAmount(op.type.spending_limit, op.date) : undefined
  if (entry) return entry.amount < group.total ? 'table-danger' : ''
  return op.type.spending_roof != null && op.type.spending_roof < group.total ? 'table-warning' : ''
}

function spendingLimitEntry(op: Operation) {
  if (!op.type.spending_limit) return null
  return limitAmount(op.type.spending_limit, op.date)
}

function rowClass(r: Row, i: number, group: Group): string[] {
  const classes: string[] = []
  if (i === 0) classes.push(groupLimitClass(group))
  if (isPlanned(r)) classes.push('table-secondary')
  return classes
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

function groupHasOperation(group: Group): boolean {
  return group.rows.some((r) => r.kind === 'operation')
}

// "+" prefills a similar movement: type and sign for groups with operations,
// accounts and amount of the first row for transfer-only groups
function plusQuery(group: Group): string {
  const firstOp = group.rows.find((r) => r.kind === 'operation')
  if (firstOp && firstOp.kind === 'operation') {
    return `/operations/new?type_id=${firstOp.op.type_id}&sign=${firstOp.op.sign}`
  }
  const firstTransfer = group.rows.find((r) => r.kind === 'transfer')
  if (!firstTransfer || firstTransfer.kind !== 'transfer') return '/transfers/new'
  const t = firstTransfer.t
  const params = new URLSearchParams()
  if (t.from_account) params.set('from', String(t.from_account.id))
  if (t.to_account) params.set('to', String(t.to_account.id))
  if (t.type) params.set('type_id', String(t.type.id))
  params.set('amount', String(t.amount))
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

function ruleId(r: Row): number | null {
  return r.kind === 'operation' ? (r.op.rule_id ?? null) : (r.t.rule_id ?? null)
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

    <tbody v-for="group in groups" :key="group.label">
      <tr v-for="(r, i) in group.rows" :key="rowKey(r)" :class="rowClass(r, i, group)">
        <td v-if="i === 0" :rowspan="group.rows.length">
          {{ group.label }}
          <router-link
            :to="plusQuery(group)"
            class="btn btn-info btn-sm float-end"
            :title="groupHasOperation(group) ? `Aggiungi ${group.label}` : 'Aggiungi trasferimento simile'"
          >+</router-link>
        </td>
        <td v-if="i === 0" :rowspan="group.rows.length">
          {{ currency(group.total) }}
          <template v-if="firstDebitOp(group)?.type.spending_roof">
            <br />
            <small v-if="!firstDebitOp(group)!.type.spending_limit || !spendingLimitEntry(firstDebitOp(group)!)">
              Tetto: ({{ currency(firstDebitOp(group)!.type.spending_roof) }})
            </small>
            <small v-else-if="spendingLimitEntry(firstDebitOp(group)!)">
              Tetto: ({{ currency(spendingLimitEntry(firstDebitOp(group)!)!.amount) }})
            </small>
          </template>
        </td>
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
                <router-link :to="`/transfers/${r.t.id}`" class="btn btn-primary btn-sm" title="Dettaglio del trasferimento">ℹ</router-link>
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
              <router-link
                v-if="ruleId(r) != null"
                class="btn btn-outline-secondary btn-sm"
                title="Modifica la ricorrenza"
                :to="`/recurrences/${ruleId(r)}/edit`"
              >✏</router-link>
            </template>
          </div>
        </td>
      </tr>
    </tbody>

    <tbody>
      <tr>
        <th colspan="2">Totale Entrate: {{ currency(totaleEntrate) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr>
        <th colspan="2">Totale Uscite: {{ currency(totaleUscite) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr>
        <th colspan="2">Totale Investiti: {{ currency(totaleInvestiti) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr>
        <th>Saldo spendibile</th>
        <th>{{ currency(saldoSpendibile) }}</th>
        <th colspan="9"></th>
      </tr>
      <tr>
        <th>Saldo patrimonio</th>
        <th>{{ currency(saldoPatrimonio) }}</th>
        <th colspan="9"></th>
      </tr>
    </tbody>
  </table>
  </div>
</template>
