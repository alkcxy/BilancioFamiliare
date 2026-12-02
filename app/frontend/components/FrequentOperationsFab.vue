<script setup lang="ts">
import { ref, computed, onUnmounted } from 'vue'
import { operationService } from '../services/operationService'
import { frequentOperations, frequentOperationQuery, FREQUENT_LIMIT } from '../utils/frequentOperations'
import type { FrequentOperation } from '../utils/frequentOperations'
import { currency } from '../utils/format'

const year = new Date().getFullYear()
const open = ref(false)
const loaded = ref(false)
const loading = ref(false)
const failed = ref(false)
const shortcuts = ref<FrequentOperation[]>([])

// concentric arcs (rem) centered on the FAB center, upper-left quadrant
const WRAPPER_W = 20
const WRAPPER_H = 16
const FAB_OFFSET = 1.5
const FAB_SIZE = 3.5
const INNER_R = 4.5
const OUTER_R = 7.5
const ARC_START = 180 // deg, screen coords (y down): 180 = left
const ARC_END = 270 // 270 = straight up

const items = computed(() =>
  shortcuts.value.map((s) => ({ ...s, to: frequentOperationQuery(s) })),
)

const positions = computed(() => {
  const n = items.value.length
  const cx = WRAPPER_W - FAB_OFFSET - FAB_SIZE / 2
  const cy = WRAPPER_H - FAB_OFFSET - FAB_SIZE / 2
  const innerCount = Math.ceil(n / 2)
  return items.value.map((item, i) => {
    const inner = i < innerCount
    const count = inner ? innerCount : n - innerCount
    const idx = inner ? i : i - innerCount
    const radius = inner ? INNER_R : OUTER_R
    const angle = count === 1 ? (ARC_START + ARC_END) / 2 : ARC_START + ((ARC_END - ARC_START) * idx) / (count - 1)
    const rad = (angle * Math.PI) / 180
    // pills on the upper part of the arc grow left/up so they stay inside the wrapper
    const transform = angle > 225 ? 'translate(-100%, -100%)' : 'translate(-50%, -50%)'
    return {
      ...item,
      style: {
        left: `${cx + radius * Math.cos(rad)}rem`,
        top: `${cy + radius * Math.sin(rad)}rem`,
        transform,
      },
    }
  })
})

async function loadOnce() {
  if (loaded.value) return
  loaded.value = true
  loading.value = true
  try {
    const ops = await operationService.year(year)
    shortcuts.value = frequentOperations(ops, FREQUENT_LIMIT)
  } catch {
    failed.value = true
  } finally {
    loading.value = false
  }
}

let hideTimer: ReturnType<typeof setTimeout> | null = null

function show() {
  if (hideTimer !== null) {
    clearTimeout(hideTimer)
    hideTimer = null
  }
  open.value = true
  loadOnce()
}

function scheduleHide() {
  if (hideTimer !== null) clearTimeout(hideTimer)
  hideTimer = setTimeout(() => {
    open.value = false
    hideTimer = null
  }, 180)
}

onUnmounted(() => {
  if (hideTimer !== null) clearTimeout(hideTimer)
})
</script>

<template>
  <div
    class="frequent-fab"
    style="position:fixed; bottom:0; right:0; width:20rem; height:16rem; z-index:1040;"
    @mouseenter="show"
    @mouseleave="scheduleHide"
    @focusin="show"
    @focusout="scheduleHide"
  >
    <div v-if="open" class="fan-layer">
      <router-link
        v-for="p in positions"
        :key="p.key"
        :to="p.to"
        class="satellite rounded-pill shadow"
        :class="p.sign === '-' ? 'satellite-out' : 'satellite-in'"
        :style="p.style"
        :title="`${p.typeName} ${p.sign === '-' ? '−' : '+'}${currency(p.amount)}${p.note ? ` — ${p.note}` : ''} (${p.count}×)`"
      >
        {{ p.typeName }} {{ p.sign === '-' ? '−' : '+' }}{{ currency(p.amount) }}
        <span class="satellite-count badge rounded-pill" style="top:-0.45rem; right:-0.45rem;">{{ p.count }}</span>
      </router-link>
    </div>

    <div v-if="open && loading" class="fan-status small text-muted">Caricamento…</div>
    <div v-else-if="open && failed" class="fan-status small alert alert-danger py-1 mb-0">
      Impossibile caricare le operazioni frequenti.
    </div>
    <div v-else-if="open && !positions.length" class="fan-status small text-muted">
      Nessuna operazione registrata a {{ year }}.
    </div>

    <router-link
      to="/operations/new"
      class="btn btn-primary rounded-circle shadow"
      style="position:absolute; bottom:1.5rem; right:1.5rem; width:3.5rem; height:3.5rem; font-size:1.75rem; line-height:1; display:flex; align-items:center; justify-content:center;"
      title="Nuova operazione"
    >+</router-link>
  </div>
</template>

<style scoped>
.fan-layer {
  position: absolute;
  inset: 0;
}

.satellite {
  position: absolute;
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  padding: 0.4rem 0.8rem;
  font-size: 0.9rem;
  font-weight: 600;
  white-space: nowrap;
  background: #fff;
  border: 1px solid rgba(0, 0, 0, 0.15);
  text-decoration: none;
  animation: fan-pop 0.15s ease-out;
}

.satellite-out {
  color: #dc3545;
}

.satellite-in {
  color: #198754;
}

.satellite-count {
  position: absolute;
  font-size: 0.7rem;
  background: #6c757d;
  color: #fff;
  border: 0.125rem solid #fff;
  box-shadow: 0 0.1rem 0.2rem rgba(0, 0, 0, 0.25);
}

.fan-status {
  position: absolute;
  top: 1rem;
  right: 1rem;
  max-width: 10rem;
  text-align: right;
}

@keyframes fan-pop {
  from {
    opacity: 0;
    scale: 0.4;
  }
  to {
    opacity: 1;
    scale: 1;
  }
}
</style>
