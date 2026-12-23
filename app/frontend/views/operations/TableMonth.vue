<script setup lang="ts">
import { ref, computed } from 'vue'
import { filterOperationsMonth, sumAmounts } from '../../utils/operationsGrouping'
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

const grouped = computed(() => filterOperationsMonth(props.operations))
const sortedSigns = computed(() => (['-', '+'] as const).filter((s) => Object.keys(grouped.value[s] ?? {}).length))

function sortedTypes(group: Record<string, Operation[]>) {
  return Object.entries(group).sort(([a], [b]) => a.localeCompare(b))
}

function spendingLimitClass(typeOps: Operation[]): string {
  if (!typeOps.length || typeOps[0].sign !== '-') return ''
  const op = typeOps[0]
  const total = sumAmounts(typeOps)
  const entry = op.type.spending_limit ? limitAmount(op.type.spending_limit, op.date) : undefined
  if (entry) return entry.amount < total ? 'table-danger' : ''
  return op.type.spending_roof != null && op.type.spending_roof < total ? 'table-warning' : ''
}

function spendingLimitEntry(op: Operation) {
  if (!op.type.spending_limit) return null
  return limitAmount(op.type.spending_limit, op.date)
}

function signTotal(sign: string): number {
  return sumAmounts(props.operations.filter((op) => op.sign === sign))
}

const monthBalance = computed(() =>
  props.operations.reduce((acc, op) => acc + (op.sign === '+' ? op.amount : -op.amount), 0),
)

// transfers share the table: grouped by category name when present, otherwise
// under Trasferimenti (both-sides) or Aggiustamenti di cassa (one-side)
function transferTypeLabel(t: CalendarTransfer): string {
  if (t.type?.name) return t.type.name
  return t.adjustment ? 'Aggiustamenti di cassa' : 'Trasferimenti'
}

const transferGroups = computed(() => {
  const groups = new Map<string, CalendarTransfer[]>()
  for (const t of props.transfers ?? []) {
    const label = transferTypeLabel(t)
    const list = groups.get(label) ?? []
    list.push(t)
    groups.set(label, list)
  }
  return [...groups.entries()]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([label, rows]) => ({
      label,
      rows: [...rows].sort((a, b) => a.day - b.day || (a.id ?? 0) - (b.id ?? 0)),
      total: rows.reduce((acc, r) => acc + Number(r.amount), 0),
    }))
})

const transfersTotal = computed(() => (props.transfers ?? []).reduce((acc, t) => acc + Number(t.amount), 0))

// note popups are keyed by kind + id: operation and transfer ids can collide
const activeNote = ref<string | null>(null)

function toggleNote(key: string) {
  activeNote.value = activeNote.value === key ? null : key
}

function opKey(op: Operation): string {
  return op.planned ? `planned-${op.master_id}-${op.date}` : `op-${op.id}`
}

function transferKey(t: CalendarTransfer): string {
  return t.planned ? `tr-planned-${t.master_id}-${t.date}` : `tr-${t.id}`
}

// "+" on a transfer group opens the form prefilled like the group's first
// row, the same idea as the operations "+" per type
function transferNewQuery(t: CalendarTransfer): string {
  const params = new URLSearchParams()
  if (t.from_account) params.set('from', String(t.from_account.id))
  if (t.to_account) params.set('to', String(t.to_account.id))
  params.set('amount', String(t.amount))
  return `/transfers/new?${params.toString()}`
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

    <template v-for="sign in sortedSigns" :key="sign">
      <tbody>
        <tr><th colspan="11">{{ sign === '-' ? 'Uscite' : 'Entrate' }}</th></tr>
      </tbody>

      <tbody
        v-for="[typeName, typeOps] in sortedTypes(grouped[sign])"
        :key="`${sign}-${typeName}`"
      >
        <tr v-for="(op, i) in typeOps" :key="opKey(op)" :class="[i === 0 ? spendingLimitClass(typeOps) : '', op.planned ? 'table-secondary' : '']">
          <td v-if="i === 0" :rowspan="typeOps.length">
            {{ typeName }}
            <router-link
              :to="`/operations/new?type_id=${op.type_id}&sign=${op.sign}`"
              class="btn btn-info btn-sm float-end"
              :title="`Aggiungi ${typeName}`"
            >+</router-link>
          </td>
          <td v-if="i === 0" :rowspan="typeOps.length">
            {{ currency(sumAmounts(typeOps)) }}
            <template v-if="op.sign === '-' && op.type.spending_roof">
              <br />
              <small v-if="!op.type.spending_limit || !spendingLimitEntry(op)">
                Tetto: ({{ currency(op.type.spending_roof) }})
              </small>
              <small v-else-if="spendingLimitEntry(op)">
                Tetto: ({{ currency(spendingLimitEntry(op)!.amount) }})
              </small>
            </template>
          </td>
          <td>{{ op.day }}</td>
          <td>{{ op.user.name }}</td>
          <td>{{ op.sign === '-' ? (op.account?.name ?? '') : '' }}</td>
          <td>{{ op.sign === '+' ? (op.account?.name ?? '') : '' }}</td>
          <td :class="op.sign === '-' ? 'negative' : ''">{{ currency(op.amount) }}</td>
          <td>
            <div v-if="op.note && !op.planned" style="position:relative">
              <button type="button" class="btn btn-info btn-sm" @click.stop="toggleNote(`op-${op.id}`)">Note</button>
              <div
                v-if="activeNote === `op-${op.id}`"
                class="card shadow"
                style="position:absolute;z-index:1050;min-width:200px;max-width:320px;left:0;top:110%"
              >
                <div class="card-body p-2">
                  <small style="white-space:pre-wrap">{{ op.note }}</small>
                </div>
              </div>
            </div>
          </td>
          <template v-if="!op.planned">
            <td><router-link :to="`/operations/${op.id}`" class="btn btn-primary btn-sm">ℹ</router-link></td>
            <td><router-link :to="`/operations/${op.id}/edit`" class="btn btn-warning btn-sm">✏</router-link></td>
            <td><button class="btn btn-danger btn-sm" @click="emit('destroy', op.id)">🗑</button></td>
          </template>
          <td v-else-if="op.master_id != null" colspan="3">
            <div class="d-flex flex-wrap gap-1 align-items-center">
              <span class="badge text-bg-secondary" title="Occorrenza prevista dalla ricorrenza">prevista</span>
              <router-link
                class="btn btn-warning btn-sm"
                title="Modifica dettagli e conferma questa occorrenza"
                :to="`/operations/new?from_planned=${op.master_id}&date=${op.date}`"
              >✏</router-link>
              <button class="btn btn-success btn-sm" title="Conferma come operazione reale" @click="emit('realize', { id: op.master_id, date: op.date })">✓</button>
              <button class="btn btn-danger btn-sm" title="Elimina questa occorrenza prevista" @click="emit('suppress', { id: op.master_id, date: op.date })">🗑</button>
            </div>
          </td>
          <td v-else colspan="3"></td>
        </tr>
      </tbody>

      <tbody>
        <tr>
          <th colspan="2">Totale {{ sign === '-' ? 'Spese' : 'Entrate' }}: {{ currency(signTotal(sign)) }}</th>
          <th colspan="9"></th>
        </tr>
      </tbody>
    </template>

    <template v-if="transferGroups.length">
      <tbody>
        <tr><th colspan="11">Trasferimenti</th></tr>
      </tbody>

      <tbody v-for="group in transferGroups" :key="`tr-group-${group.label}`">
        <tr v-for="(t, i) in group.rows" :key="transferKey(t)" :class="t.planned ? 'table-secondary' : ''">
          <td v-if="i === 0" :rowspan="group.rows.length">
            {{ group.label }}
            <router-link
              :to="transferNewQuery(group.rows[0])"
              class="btn btn-info btn-sm float-end"
              title="Aggiungi trasferimento simile"
            >+</router-link>
          </td>
          <td v-if="i === 0" :rowspan="group.rows.length">{{ currency(group.total) }}</td>
          <td>{{ t.day }}</td>
          <td>{{ t.user?.name ?? '' }}</td>
          <td>{{ t.from_account?.name ?? '' }}</td>
          <td>{{ t.to_account?.name ?? '' }}</td>
          <td>{{ currency(t.amount) }}</td>
          <td>
            <div v-if="t.note && !t.planned && t.id" style="position:relative">
              <button type="button" class="btn btn-info btn-sm" @click.stop="toggleNote(`tr-${t.id}`)">Note</button>
              <div
                v-if="activeNote === `tr-${t.id}`"
                class="card shadow"
                style="position:absolute;z-index:1050;min-width:200px;max-width:320px;left:0;top:110%"
              >
                <div class="card-body p-2">
                  <small style="white-space:pre-wrap">{{ t.note }}</small>
                </div>
              </div>
            </div>
          </td>
          <td colspan="3">
            <div class="d-flex flex-wrap gap-1 align-items-center">
              <template v-if="!t.planned && t.id">
                <router-link :to="`/transfers/${t.id}/edit`" class="btn btn-warning btn-sm" title="Modifica il trasferimento">✏</router-link>
                <button type="button" class="btn btn-danger btn-sm" title="Elimina il trasferimento" @click="emit('destroy-transfer', t.id)">🗑</button>
              </template>
              <template v-else-if="t.planned && t.master_id != null">
                <span class="badge text-bg-secondary" title="Occorrenza prevista dalla ricorrenza">prevista</span>
                <button
                  type="button"
                  class="btn btn-success btn-sm"
                  title="Conferma come trasferimento reale"
                  @click="emit('realize-transfer', { id: t.master_id, date: t.date })"
                >✓</button>
                <button
                  type="button"
                  class="btn btn-danger btn-sm"
                  title="Elimina questa occorrenza prevista"
                  @click="emit('suppress-transfer', { id: t.master_id, date: t.date })"
                >🗑</button>
              </template>
            </div>
          </td>
        </tr>
      </tbody>

      <tbody>
        <tr>
          <th colspan="2">Totale Trasferimenti: {{ currency(transfersTotal) }}</th>
          <th colspan="9"></th>
        </tr>
      </tbody>
    </template>

    <tbody>
      <tr>
        <th>Saldo</th>
        <th>{{ currency(monthBalance) }}</th>
        <th colspan="9"></th>
      </tr>
    </tbody>
  </table>
  </div>
</template>
