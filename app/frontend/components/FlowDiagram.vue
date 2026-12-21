<script setup lang="ts">
import { ref, computed } from 'vue'
import { currency, axisEuro } from '../utils/format'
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
      // Base control point pulled toward the diagram center, plus a perpendicular
      // offset to the left of the travel direction: opposite flows between the
      // same pair bow to opposite sides instead of overlapping.
      const BOW = 36
      const cx = CX + (mx - CX) * 0.55 - uy * BOW
      const cy = CY + (my - CY) * 0.55 + ux * BOW
      return {
        key: `${l.from_id}-${l.to_id}`,
        d: `M ${x1} ${y1} Q ${cx} ${cy} ${x2} ${y2}`,
        width: strokeWidth(l.amount),
        label: `${l.from_name} → ${l.to_name}: ${currency(l.amount)}`,
      }
    })
    .filter((g): g is NonNullable<typeof g> => g !== null),
)

const radialGeoms = computed(() =>
  nodes.value.flatMap((n) => {
    const geoms: { key: string; testid: string; color: string; marker: string; d: string; width: number; label: string }[] = []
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
      })
    }
    return geoms
  }),
)

function shortName(name: string): string {
  return name.length > 14 ? `${name.slice(0, 13)}…` : name
}

// Hover tooltip: the exact amounts appear on demand instead of permanent
// labels, to avoid overlapping texts when there are many flows.
const container = ref<HTMLElement | null>(null)
const tooltip = ref<{ x: number; y: number; text: string } | null>(null)

function showTooltip(event: MouseEvent, text: string) {
  const rect = container.value?.getBoundingClientRect()
  if (!rect) return
  tooltip.value = { x: event.clientX - rect.left + 12, y: event.clientY - rect.top + 12, text }
}

function hideTooltip() {
  tooltip.value = null
}
</script>

<template>
  <div ref="container" class="flow-diagram">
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
        :aria-label="l.label"
        :data-testid="`flow-link-${l.key}`"
        class="flow-arrow"
        @mouseenter="showTooltip($event, l.label)"
        @mouseleave="hideTooltip"
      />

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
        :aria-label="g.label"
        :data-testid="g.testid"
        class="flow-arrow"
        @mouseenter="showTooltip($event, g.label)"
        @mouseleave="hideTooltip"
      />

      <g
        v-for="n in nodes"
        :key="n.account_id"
        :data-testid="`flow-node-${n.account_id}`"
        class="flow-node"
        @mouseenter="showTooltip($event, `${n.name}: ${currency(n.balance)}`)"
        @mouseleave="hideTooltip"
      >
        <circle :cx="n.x" :cy="n.y" :r="NODE_R" fill="#f8f9fa" stroke="#6c757d" stroke-width="1.5" />
        <text :x="n.x" :y="n.y" text-anchor="middle" dominant-baseline="central" font-size="10" fill="#212529">{{ axisEuro(n.balance) }}</text>
        <text :x="n.x" :y="n.y + NODE_R + 16" text-anchor="middle" font-size="12" fill="#212529">{{ shortName(n.name) }}</text>
      </g>
    </svg>

    <div v-if="tooltip" class="flow-tooltip" :style="{ left: `${tooltip.x}px`, top: `${tooltip.y}px` }">
      {{ tooltip.text }}
    </div>

    <p class="text-muted small mt-2 mb-0">
      Spessore della freccia proporzionale all'importo:
      <span class="text-success">verde</span> = entrate,
      <span class="text-danger">rosso</span> = uscite,
      <span class="text-primary">blu</span> = trasferimenti tra conti.
      Nei cerchi il saldo del conto: passa il mouse su conti e frecce per gli importi esatti.
    </p>
  </div>
</template>

<style scoped>
.flow-diagram {
  position: relative;
}

.flow-arrow {
  cursor: pointer;
}

.flow-node {
  cursor: pointer;
}

.flow-tooltip {
  position: absolute;
  z-index: 10;
  pointer-events: none;
  white-space: nowrap;
  background: #212529;
  color: #fff;
  font-size: 12px;
  padding: 4px 8px;
  border-radius: 4px;
}
</style>
