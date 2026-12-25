<script setup lang="ts">
import { computed } from 'vue'
import { filterOperationsYear, sumAmounts } from '../../utils/operationsGrouping'
import { limitAmount } from '../../utils/spendingLimit'
import { signedAmountOfTransfer } from '../../utils/cashDirection'
import { currency } from '../../utils/format'
import { MONTHS } from '../../utils/months'
import type { CalendarTransfer, Direction, Operation } from '../../types'

const props = defineProps<{
  operations: Operation[]
  operationsPrev: Operation[]
  transfers: CalendarTransfer[]
  transfersPrev: CalendarTransfer[]
  year: number
}>()

const grouped = computed(() => filterOperationsYear(props.operations))
const groupedPrev = computed(() => filterOperationsYear(props.operationsPrev))

// Cash direction of a transfer comes from the backend (Movement#direction,
// same precedence as SIGNED_AMOUNT_SQL): orphans fall back to the stored sign,
// a null side is external money, investment accounts mark the spendable
// perimeter, internal movements between spendable accounts never count.
function pairLabel(t: CalendarTransfer): string {
  return `${t.from_account?.name ?? '—'} → ${t.to_account?.name ?? '—'}`
}

interface YearRow {
  label: string
  ops: Operation[]
  transfers: CalendarTransfer[]
  monthTotals: Record<number, number>
  total: number
}

interface YearSection {
  key: string
  title: string
  sign: '-' | '+' | null
  totalTitle: string | null
  signed: boolean
  rows: YearRow[]
}

function buildRow(label: string, ops: Operation[], transfers: CalendarTransfer[], signed: boolean): YearRow {
  const monthTotals: Record<number, number> = {}
  for (let m = 1; m <= 12; m++) {
    monthTotals[m] =
      ops.filter((o) => o.month === m).reduce((acc, o) => acc + Number(o.amount), 0) +
      transfers
        .filter((t) => t.month === m)
        .reduce((acc, t) => acc + (signed ? signedAmountOfTransfer(t) : Number(t.amount)), 0)
  }
  const total = Object.values(monthTotals).reduce((acc, v) => acc + v, 0)
  return { label, ops, transfers, monthTotals, total }
}

// One matrix, four sections by cash direction. Operations keep their sign
// section; transfers join the row of their category inside the section of
// their direction, or get their own account-pair row when uncategorized.
// The Investiti section holds the flows to and from investment accounts:
// its cells are net signed, so disinvested flows subtract. Planned
// occurrences sum into the cells like planned operations already do.
const sections = computed<YearSection[]>(() => {
  const defs: {
    key: string
    title: string
    sign: '-' | '+' | null
    directions: Direction[]
    totalTitle: string | null
    signed: boolean
  }[] = [
    { key: 'cost', title: `Spese del ${props.year}`, sign: '-', directions: ['cost'], totalTitle: 'Totale Spese', signed: false },
    { key: 'income', title: `Entrate del ${props.year}`, sign: '+', directions: ['income'], totalTitle: 'Totale Entrate', signed: false },
    {
      key: 'invested',
      title: `Investiti del ${props.year}`,
      sign: null,
      directions: ['invested', 'disinvested'],
      totalTitle: 'Totale Investiti',
      signed: true,
    },
    { key: 'internal', title: `Giroconti interni del ${props.year}`, sign: null, directions: ['internal'], totalTitle: null, signed: false },
  ]
  const result: YearSection[] = []
  for (const def of defs) {
    const opsByLabel = new Map<string, Operation[]>()
    const transfersByLabel = new Map<string, CalendarTransfer[]>()
    if (def.sign) {
      for (const [typeName, typeOps] of Object.entries(grouped.value[def.sign].types)) {
        opsByLabel.set(typeName, typeOps)
      }
    }
    for (const t of props.transfers) {
      if (!def.directions.includes(t.direction)) continue
      const label = t.type?.name ?? pairLabel(t)
      const list = transfersByLabel.get(label) ?? []
      list.push(t)
      transfersByLabel.set(label, list)
    }
    const labels = new Set([...opsByLabel.keys(), ...transfersByLabel.keys()])
    const rows = [...labels]
      .map((label) => buildRow(label, opsByLabel.get(label) ?? [], transfersByLabel.get(label) ?? [], def.signed))
      .sort((a, b) => a.label.localeCompare(b.label))
    if (rows.length) {
      result.push({
        key: def.key,
        title: def.title,
        sign: def.sign,
        totalTitle: def.totalTitle,
        signed: def.signed,
        rows,
      })
    }
  }
  return result
})

function prevMonthDiff(row: YearRow, monthId: number): number | null {
  if (monthId <= 1) return null
  const cur = row.ops.filter((op) => op.month === monthId)
  if (cur.length <= 1) return null
  const prev = row.ops.filter((op) => op.month === monthId - 1)
  return sumAmounts(cur) - sumAmounts(prev)
}

// limit highlighting on the cell total, which counts the merged transfers too,
// like the group subtotal of the month table. The limit counts cost and
// invested flows of the category: the invested transfers sit in their own
// section, so they are added back to the cell total.
function spendingLimitClass(row: YearRow, monthId: number): string {
  const monthOps = row.ops.filter((op) => op.month === monthId)
  if (!monthOps.length || monthOps[0].sign !== '-') return ''
  const op = monthOps[0]
  const invested = props.transfers
    .filter((t) => t.month === monthId && t.type?.name === op.type.name && t.direction === 'invested')
    .reduce((acc, t) => acc + Number(t.amount), 0)
  const total = row.monthTotals[monthId] + invested
  const entry = op.type.spending_limit ? limitAmount(op.type.spending_limit, op.date) : undefined
  if (entry) return entry.amount < total ? 'table-danger' : ''
  return op.type.spending_roof != null && op.type.spending_roof < total ? 'table-warning' : ''
}

function plusQuery(row: YearRow): string {
  const firstOp = row.ops[0]
  if (firstOp) return `/operations/new?type_id=${firstOp.type_id}&sign=${firstOp.sign}`
  const t = row.transfers[0]
  if (!t) return '/transfers/new'
  const params = new URLSearchParams()
  if (t.from_account) params.set('from', String(t.from_account.id))
  if (t.to_account) params.set('to', String(t.to_account.id))
  if (t.type) params.set('type_id', String(t.type.id))
  params.set('amount', String(t.amount))
  return `/transfers/new?${params.toString()}`
}

// Spendable balance: external income minus external costs minus the net flow
// into investment accounts, i.e. minus the signed amount of every row.
// Internal giroconti have signed amount zero and never count.
function balance(monthId: number, grp = grouped.value, transfers = props.transfers): number {
  const opsIn = sumAmounts(grp['+']?.months[monthId] ?? [])
  const opsOut = sumAmounts(grp['-']?.months[monthId] ?? [])
  const transfersSigned = transfers
    .filter((t) => t.month === monthId)
    .reduce((acc, t) => acc + signedAmountOfTransfer(t), 0)
  return opsIn - opsOut - transfersSigned
}

// Patrimonio balance: only flows that cross the external perimeter count
// (income and cost directions); flows toward or from investment accounts
// move money between own accounts and leave the patrimonio unchanged.
function patrimonioBalance(monthId: number, grp = grouped.value, transfers = props.transfers): number {
  const opsIn = sumAmounts(grp['+']?.months[monthId] ?? [])
  const opsOut = sumAmounts(grp['-']?.months[monthId] ?? [])
  const external = transfers
    .filter((t) => t.month === monthId && (t.direction === 'income' || t.direction === 'cost'))
    .reduce((acc, t) => acc + (t.direction === 'income' ? Number(t.amount) : -Number(t.amount)), 0)
  return opsIn - opsOut + external
}

function cumulativeBalance(upToMonth: number): number {
  let total = 0
  for (let m = 1; m <= upToMonth; m++) total += balance(m)
  return total
}

function quarterlyBalance(qStart: number, grp = grouped.value, transfers = props.transfers): number {
  return balance(qStart, grp, transfers) + balance(qStart + 1, grp, transfers) + balance(qStart + 2, grp, transfers)
}

function yearBalance(ops: Operation[], transfers: CalendarTransfer[]): number {
  const opsBalance = ops.reduce((acc, op) => acc + (op.sign === '+' ? op.amount : -op.amount), 0)
  return opsBalance - transfers.reduce((acc, t) => acc + signedAmountOfTransfer(t), 0)
}

function yearPatrimonio(ops: Operation[], transfers: CalendarTransfer[]): number {
  const opsBalance = ops.reduce((acc, op) => acc + (op.sign === '+' ? op.amount : -op.amount), 0)
  const external = transfers
    .filter((t) => t.direction === 'income' || t.direction === 'cost')
    .reduce((acc, t) => acc + (t.direction === 'income' ? Number(t.amount) : -Number(t.amount)), 0)
  return opsBalance + external
}

// section totals sum the row cells, so the transfers of the section count
// too, like the footer of the month table (sections without a total title,
// like the internal giroconti, have no total row)
function sectionMonthSum(section: YearSection, monthId: number): number {
  if (!section.totalTitle) return 0
  return section.rows.reduce((acc, row) => acc + (row.monthTotals[monthId] ?? 0), 0)
}

function sectionYearSum(section: YearSection): number {
  if (!section.totalTitle) return 0
  return section.rows.reduce((acc, row) => acc + row.total, 0)
}

const QUARTERS = [1, 4, 7, 10]
</script>

<template>
  <div class="table-responsive">
  <table class="table table-striped table-bordered table-sm table-hover">
    <template v-for="section in sections" :key="section.key">
      <thead>
        <tr>
          <th>{{ section.title }}</th>
          <th v-for="m in MONTHS" :key="m._id">
            <router-link :to="`/operations/${year}/${m.id}`">{{ m.abbr }}</router-link>
          </th>
          <th>Totale</th>
          <th>Media</th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="row in section.rows" :key="row.label">
          <td>
            {{ row.label }}
            <router-link
              :to="plusQuery(row)"
              class="btn btn-primary btn-sm float-end"
              :title="row.ops.length ? `Aggiungi ${row.label}` : 'Aggiungi trasferimento simile'"
            >+</router-link>
          </td>
          <td v-for="m in MONTHS" :key="m._id" :class="spendingLimitClass(row, m._id)">
            {{ currency(row.monthTotals[m._id]) }}
            <div v-if="prevMonthDiff(row, m._id) !== null" title="Variazione rispetto al mese precedente">
              ({{ currency(prevMonthDiff(row, m._id)!) }})
            </div>
          </td>
          <td>{{ currency(row.total) }}</td>
          <td>{{ currency(row.total / 12) }}</td>
        </tr>
        <template v-if="section.totalTitle">
          <tr>
            <th>{{ section.title }}</th>
            <th v-for="m in MONTHS" :key="m._id">
              <router-link :to="`/operations/${year}/${m.id}`">{{ m.abbr }}</router-link>
            </th>
            <th>Totale</th>
            <th>Media</th>
          </tr>
          <tr>
            <th>{{ section.totalTitle }}</th>
            <th v-for="m in MONTHS" :key="m._id">
              {{ currency(sectionMonthSum(section, m._id)) }}
            </th>
            <th>{{ currency(sectionYearSum(section)) }}</th>
            <td>-</td>
          </tr>
        </template>
      </tbody>
    </template>

    <tbody>
      <tr>
        <th>Saldo spendibile</th>
        <th v-for="m in MONTHS" :key="m._id">{{ currency(balance(m._id)) }}</th>
        <th>{{ currency(yearBalance(operations, transfers)) }}</th>
        <td>-</td>
      </tr>
      <tr>
        <th>Saldo patrimonio</th>
        <th v-for="m in MONTHS" :key="m._id">{{ currency(patrimonioBalance(m._id)) }}</th>
        <th>{{ currency(yearPatrimonio(operations, transfers)) }}</th>
        <td>-</td>
      </tr>
      <tr>
        <th>Saldo Cumulativo</th>
        <th v-for="m in MONTHS" :key="m._id">{{ currency(cumulativeBalance(m._id)) }}</th>
        <th :rowspan="2" title="Differenza tra saldo anno corrente e anno precedente">
          {{ currency(yearBalance(operations, transfers) - yearBalance(operationsPrev, transfersPrev)) }}
        </th>
        <td>-</td>
      </tr>
      <tr>
        <th>Saldo Trimestrale</th>
        <th
          v-for="q in QUARTERS"
          :key="q"
          colspan="3"
          style="text-align:center;border-right:1px solid #ccc"
        >
          {{ currency(quarterlyBalance(q)) }}
          <br />
          <small title="Variazione rispetto allo stesso trimestre dell'anno precedente">
            Var. trim. anno prec.: ({{ currency(quarterlyBalance(q) - quarterlyBalance(q, groupedPrev, transfersPrev)) }})
          </small>
        </th>
        <td>-</td>
      </tr>
    </tbody>
  </table>
  </div>
</template>
