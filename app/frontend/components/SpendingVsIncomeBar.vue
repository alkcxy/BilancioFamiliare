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

function colorFor(name: string): string {
  let h = 0
  for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) % 360
  return `hsl(${h}, 65%, 50%)`
}

const segments = computed(() =>
  props.incomeRef > 0
    ? props.byType.map((t) => ({ ...t, pct: (t.amount / props.incomeRef) * 100, color: colorFor(t.name) }))
    : [],
)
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
        <div class="spending-marker" style="left: 100%"></div>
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
