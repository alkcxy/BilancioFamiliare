<script setup lang="ts">
import { computed } from 'vue'
import { currency } from '../utils/format'
import type { SpendingSegment } from '../types'

const props = defineProps<{
  title: string
  incomeRef: number
  totalSpending: number
  byType: SpendingSegment[]
  over: boolean
}>()

// golden-angle hue per segment index, offset to keep red (reserved for the
// "over" state) out of the category palette
const GOLDEN_ANGLE = 137.508

function colorForIndex(i: number): string {
  const h = (i * GOLDEN_ANGLE + 210) % 360
  return `hsl(${h.toFixed(1)}, 70%, 45%)`
}

const LUMP_THRESHOLD = 0.1

const scale = computed(() => Math.max(props.incomeRef, props.totalSpending))

const segments = computed(() => {
  if (scale.value <= 0) return []
  const threshold = props.totalSpending * LUMP_THRESHOLD
  const big = props.byType.filter((t) => t.amount >= threshold)
  const small = props.byType.filter((t) => t.amount < threshold)
  const lumped = small.length
    ? [...big, { type_id: -1, name: 'Altro', amount: small.reduce((s, t) => s + t.amount, 0) }]
    : big
  return lumped.map((t, i) => ({ ...t, pct: Math.max(0, (t.amount / scale.value) * 100), color: colorForIndex(i) }))
})

const markerPct = computed(() => {
  if (scale.value <= 0) return 100
  return Math.min(100, Math.max(0, (props.incomeRef / scale.value) * 100))
})
</script>

<template>
  <div class="card mb-3">
    <div class="card-header d-flex justify-content-between align-items-center">
      <strong>{{ title }}</strong>
      <span :class="over ? 'text-danger fw-bold' : 'text-success'">
        {{ over ? 'Sforato' : 'Entro il budget' }} — {{ currency(totalSpending) }} su {{ currency(incomeRef) }}
      </span>
    </div>
    <div class="card-body">
      <div class="spending-bar" :class="{ over }">
        <div
          v-for="seg in segments"
          :key="seg.type_id"
          class="spending-segment"
          :style="{ width: seg.pct + '%', backgroundColor: seg.color }"
          :title="`${seg.name}: ${currency(seg.amount)}`"
        ></div>
        <div class="spending-marker" :style="{ left: markerPct + '%' }"></div>
      </div>
      <div class="small text-muted mt-1">
        <span v-for="seg in segments" :key="seg.type_id" class="me-3">
          <span class="legend-dot" :style="{ backgroundColor: seg.color }"></span>
          {{ seg.name }} {{ currency(seg.amount) }}
        </span>
      </div>
    </div>
  </div>
</template>

<style scoped>
.spending-bar {
  position: relative;
  display: flex;
  height: 1.5rem;
  background: #e9ecef;
  border-radius: 0.25rem;
}
.spending-segment {
  height: 100%;
  flex: none;
}
.spending-bar.over {
  outline: 2px solid #dc3545;
}
.spending-marker {
  position: absolute;
  top: -0.25rem;
  bottom: -0.25rem;
  width: 2px;
  background: #212529;
}
.legend-dot {
  display: inline-block;
  width: 0.6rem;
  height: 0.6rem;
  border-radius: 50%;
  margin-right: 0.25rem;
}
</style>
