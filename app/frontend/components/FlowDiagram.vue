<script setup lang="ts">
import { computed } from 'vue'
import { currency } from '../utils/format'
import type { FlowsBetweenRow, FlowsPerAccountRow } from '../types'

// Flow diagram: accounts as nodes on a ring, money movements as arrows whose
// stroke width is proportional to the amount. Blue = transfer between accounts,
// green = money entering the account, red = money leaving it.
const props = defineProps<{
  accounts: FlowsPerAccountRow[]
  links: FlowsBetweenRow[]
}>()

const WIDTH = 800
const HEIGHT = 520
const CX = WIDTH / 2
const CY = HEIGHT / 2
const RING = 150
const NODE_R = 32
const RADIAL = 64
const ANGLE_OFFSET = 0.22

const nodes = computed(() => {
  const n = Math.max(props.accounts.length, 1)
  return props.accounts.map((a, i) => {
    const angle = -Math.PI / 2 + (i * 2 * Math.PI) / n
    return {
      ...a,
      x: CX + RING * Math.cos(angle),
      y: CY + RING * Math.sin(angle),
      inUx: Math.cos(angle - ANGLE_OFFSET),
      inUy: Math.sin(angle - ANGLE_OFFSET),
      outUx: Math.cos(angle + ANGLE_OFFSET),
      outUy: Math.sin(angle + ANGLE_OFFSET),
    }
  })
})

const maxValue = computed(() => {
  const values = [
    ...props.links.map((l) => l.amount),
    ...props.accounts.flatMap((a) => [a.in, a.out]),
  ]
  return Math.max(...values, 1)
})

function strokeWidth(value: number): number {
  if (value <= 0) return 0
  return 1.5 + 9 * (value / maxValue.value)
}

const linkGeoms = computed(() =>
  props.links
    .map((l) => {
      const from = nodes.value.find((n) => n.account_id === l.from_id)
      const to = nodes.value.find((n) => n.account_id === l.to_id)
      if (!from || !to) return null
      const dx = to.x - from.x
      const dy = to.y - from.y
      const dist = Math.hypot(dx, dy) || 1
      const ux = dx / dist
      const uy = dy / dist
      const x1 = from.x + ux * (NODE_R + 2)
      const y1 = from.y + uy * (NODE_R + 2)
      const x2 = to.x - ux * (NODE_R + 8)
      const y2 = to.y - uy * (NODE_R + 8)
      const mx = (x1 + x2) / 2
      const my = (y1 + y2) / 2
      const cx = CX + (mx - CX) * 0.55
      const cy = CY + (my - CY) * 0.55
      // label on the curve midpoint (t=0.5 of the quadratic Bezier), offset
      // radially outward from the diagram center so it does not sit on the line
      const lx = 0.25 * x1 + 0.5 * cx + 0.25 * x2
      const ly = 0.25 * y1 + 0.5 * cy + 0.25 * y2
      const ox = lx - CX
      const oy = ly - CY
      const olen = Math.hypot(ox, oy) || 1
      return {
        key: `${l.from_id}-${l.to_id}`,
        d: `M ${x1} ${y1} Q ${cx} ${cy} ${x2} ${y2}`,
        width: strokeWidth(l.amount),
        label: `${l.from_name} → ${l.to_name}: ${currency(l.amount)}`,
        amountText: currency(l.amount),
        labelX: lx + (ox / olen) * 14,
        labelY: ly + (oy / olen) * 14,
      }
    })
    .filter((g): g is NonNullable<typeof g> => g !== null),
)

const radialGeoms = computed(() =>
  nodes.value.flatMap((n) => {
    const geoms = []
    if (n.in > 0) {
      const x1 = n.x + n.inUx * (NODE_R + RADIAL)
      const y1 = n.y + n.inUy * (NODE_R + RADIAL)
      const x2 = n.x + n.inUx * (NODE_R + 6)
      const y2 = n.y + n.inUy * (NODE_R + 6)
      geoms.push({
        key: `in-${n.account_id}`,
        testid: `flow-in-${n.account_id}`,
        color: '#198754',
        marker: 'url(#flow-arrow-green)',
        d: `M ${x1} ${y1} L ${x2} ${y2}`,
        width: strokeWidth(n.in),
        label: `Entrate ${n.name}: ${currency(n.in)}`,
        amountText: currency(n.in),
        labelX: (x1 + x2) / 2 - n.inUy * 14,
        labelY: (y1 + y2) / 2 + n.inUx * 14,
      })
    }
    if (n.out > 0) {
      const x1 = n.x + n.outUx * (NODE_R + 6)
      const y1 = n.y + n.outUy * (NODE_R + 6)
      const x2 = n.x + n.outUx * (NODE_R + RADIAL)
      const y2 = n.y + n.outUy * (NODE_R + RADIAL)
      geoms.push({
        key: `out-${n.account_id}`,
        testid: `flow-out-${n.account_id}`,
        color: '#dc3545',
        marker: 'url(#flow-arrow-red)',
        d: `M ${x1} ${y1} L ${x2} ${y2}`,
        width: strokeWidth(n.out),
        label: `Uscite ${n.name}: ${currency(n.out)}`,
        amountText: currency(n.out),
        labelX: (x1 + x2) / 2 - n.outUy * 14,
        labelY: (y1 + y2) / 2 + n.outUx * 14,
      })
    }
    return geoms
  }),
)

function shortName(name: string): string {
  return name.length > 14 ? `${name.slice(0, 13)}…` : name
}
</script>

<template>
  <div class="flow-diagram">
    <svg :viewBox="`0 0 ${WIDTH} ${HEIGHT}`" class="w-100" role="img" aria-label="Diagramma dei flussi di cassa">
      <defs>
        <marker id="flow-arrow-blue" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="4" markerHeight="4" orient="auto">
          <path d="M 0 0 L 10 5 L 0 10 z" fill="#0d6efd" />
        </marker>
        <marker id="flow-arrow-green" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="4" markerHeight="4" orient="auto">
          <path d="M 0 0 L 10 5 L 0 10 z" fill="#198754" />
        </marker>
        <marker id="flow-arrow-red" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="4" markerHeight="4" orient="auto">
          <path d="M 0 0 L 10 5 L 0 10 z" fill="#dc3545" />
        </marker>
      </defs>

      <path
        v-for="l in linkGeoms"
        :key="l.key"
        :d="l.d"
        fill="none"
        stroke="#0d6efd"
        :stroke-width="l.width"
        stroke-linecap="round"
        marker-end="url(#flow-arrow-blue)"
        opacity="0.85"
        :data-testid="`flow-link-${l.key}`"
      >
        <title>{{ l.label }}</title>
      </path>

      <path
        v-for="g in radialGeoms"
        :key="g.key"
        :d="g.d"
        fill="none"
        :stroke="g.color"
        :stroke-width="g.width"
        stroke-linecap="round"
        :marker-end="g.marker"
        opacity="0.85"
        :data-testid="g.testid"
      >
        <title>{{ g.label }}</title>
      </path>

      <text
        v-for="l in linkGeoms"
        :key="`label-${l.key}`"
        :x="l.labelX"
        :y="l.labelY"
        text-anchor="middle"
        dominant-baseline="middle"
        font-size="11"
        font-weight="600"
        fill="#0d6efd"
        stroke="#ffffff"
        stroke-width="3"
        paint-order="stroke"
        :data-testid="`flow-link-label-${l.key}`"
      >{{ l.amountText }}</text>

      <text
        v-for="g in radialGeoms"
        :key="`label-${g.key}`"
        :x="g.labelX"
        :y="g.labelY"
        text-anchor="middle"
        dominant-baseline="middle"
        font-size="11"
        font-weight="600"
        :fill="g.color"
        stroke="#ffffff"
        stroke-width="3"
        paint-order="stroke"
        :data-testid="`${g.testid}-label`"
      >{{ g.amountText }}</text>

      <g v-for="n in nodes" :key="n.account_id" :data-testid="`flow-node-${n.account_id}`">
        <circle :cx="n.x" :cy="n.y" :r="NODE_R" fill="#f8f9fa" stroke="#6c757d" stroke-width="1.5" />
        <text :x="n.x" :y="n.y + NODE_R + 16" text-anchor="middle" font-size="12" fill="#212529">{{ shortName(n.name) }}</text>
      </g>
    </svg>
    <p class="text-muted small mt-2 mb-0">
      Spessore della freccia proporzionale all'importo:
      <span class="text-success">verde</span> = entrate,
      <span class="text-danger">rosso</span> = uscite,
      <span class="text-primary">blu</span> = trasferimenti tra conti.
      Passa il mouse sulle frecce per gli importi esatti.
    </p>
  </div>
</template>
